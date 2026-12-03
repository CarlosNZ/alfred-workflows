// The script of a note's page, Preview in the window's web view, inlined into
// each bundle's view.html (notePageHtml in lib.js). It renders window.NOTE from
// note.js beside it (null in a window that opened in Edit) with markdown-it,
// resolving links and images against window.NOTE_BASES. See
// dev/docs/view-mode.md.
//
// The page tells the window things by changing its URL's fragment, which the
// web view reports with its `changed` event (scripts/changed.sh):
//
//   #ready-<opacity>-<rrggbb>-<n>
//                          the note has been drawn: show the web view at
//                          <opacity> (it starts at 0, hiding WebKit's own
//                          fill), and in a quick view the strip above it in
//                          the page's background colour <rrggbb> (left out
//                          if it can't be read)
//   #t-<line>-<x|o>-<n>    the task box of source line <line> (from 0) was
//                          ticked (x) or unticked (o)
//
// <n> counts the page's messages, so that each one changes the URL.
//
// Only function declarations at the top level: Copy as Rich Text
// (noteRichHtml in lib.js) and dev/test-window.sh load this file in JXA,
// without a document, for noteMarkdown.

// A markdown-it renderer for notes: the parser with task boxes from
// scripts/note-tasks.js (inlined before this), with file: URLs allowed and,
// with `bases` (see noteResolvedAddress), relative and "~/" addresses
// resolved against them. Every address markdown-it reads goes through
// normalizeLink and then validateLink, so these two are the only places
// addresses are changed or refused.
function noteMarkdown(markdownit, bases) {
  const md = noteTaskParser(markdownit);
  md.validateLink = noteLinkAllowed;
  if (bases) {
    const normalise = md.normalizeLink;
    md.normalizeLink = (url) => noteResolvedAddress(normalise(url), bases);
  }
  return md;
}

// markdown-it's own check of an address, but allowing file: URLs, which point
// at a local file by its full address: refuses javascript: and vbscript:, and
// data: other than a GIF, PNG, JPEG or WebP image.
function noteLinkAllowed(url) {
  const value = url.trim().toLowerCase();
  if (/^(javascript|vbscript):/.test(value)) return false;
  if (value.startsWith("data:")) return /^data:image\/(gif|png|jpeg|webp);/.test(value);
  return true;
}

// `address`, as markdown-it has normalised it (percent-encoded), resolved
// against `bases`, { folder, home }, the percent-encoded file:// URLs of the
// notes folder and the home folder, each ending in "/": a relative path from
// the notes folder, one starting "~/" from the home folder. An address with a
// scheme, an absolute path and a fragment are left as they are, and "./" and
// "../" are left for WebKit. See "The renderer" in dev/docs/view-mode.md.
function noteResolvedAddress(address, bases) {
  if (!address || /^[a-z][a-z0-9+.-]*:/i.test(address) || /^[#/]/.test(address)) return address;
  if (address.startsWith("~/")) return bases.home + address.slice(2);
  return bases.folder + address;
}

// Gives the page the note's font size and, when sticky, its colour, from
// note.js, so they change with the note's without view.html being rewritten.
// Run in the page's head, before anything is drawn.
function showNoteLook() {
  const root = document.documentElement.style;
  if (typeof NOTE_TINT === "string") root.setProperty("--tint", NOTE_TINT);
  if (typeof NOTE_FONT_SIZE === "number" && NOTE_FONT_SIZE > 0) root.setProperty("--font-size", `${NOTE_FONT_SIZE}px`);
}

// Renders the note, keeps the scroll position across reloads, fades the text
// at the top and bottom while there's more beyond, sends task ticks, and
// says when the note has been drawn. `form` is "quick" or
// "sticky".
function startNotePage(form) {
  if (typeof NOTE !== "string") return;
  let messages = 0;
  const send = (message) => history.replaceState(null, "", `#${message}-${++messages}`);

  const note = document.getElementById("note");
  if (typeof markdownit === "function") {
    const bases = typeof NOTE_BASES === "object" && NOTE_BASES ? NOTE_BASES : null;
    note.innerHTML = noteMarkdown(markdownit, bases).render(NOTE);
  } else {
    // markdown-it didn't load: the note as plain text, rather than nothing.
    const pre = document.createElement("pre");
    pre.textContent = NOTE;
    note.appendChild(pre);
  }

  // The page reloads when a tick is refused, after a switch from Edit, and
  // when a sticky note's colour or the note's font size changes: each time
  // it opens where it was.
  try {
    const saved = sessionStorage.getItem("scrollY");
    if (saved !== null) note.scrollTop = Number(saved);
    addEventListener("pagehide", () => sessionStorage.setItem("scrollY", String(note.scrollTop)));
  } catch (e) {
    // No session storage: the page opens at the top.
  }

  // The fade at each edge shows while there's more beyond it, shortening
  // over the last of the scroll, so the start and end of the note are never
  // faded.
  const fade = () => {
    const most = 5 * parseFloat(getComputedStyle(note).fontSize);
    const length = (beyond) => `${Math.max(0, Math.min(most, beyond))}px`;
    note.style.setProperty("--fade-top", length(note.scrollTop));
    note.style.setProperty("--fade-bottom", length(note.scrollHeight - note.scrollTop - note.clientHeight));
  };
  fade();
  note.addEventListener("scroll", fade, { passive: true });
  addEventListener("resize", fade);
  for (const image of note.querySelectorAll("img")) image.addEventListener("load", fade);

  document.addEventListener("change", (event) => {
    const box = event.target;
    if (!box.matches("input[type=checkbox][data-line]")) return;
    box.parentElement.classList.toggle("done", box.checked);
    send(`t-${box.dataset.line}-${box.checked ? "x" : "o"}`);
  });

  // Two animation frames after rendering, the note has been drawn. Shown any
  // sooner (one frame after rendering), the web view showed WebKit's own
  // fill for a moment in a sticky window.
  requestAnimationFrame(() => requestAnimationFrame(() => send(`ready-${notePageOpacity(form)}${notePagePanel()}`)));
}

// The page's background colour as "-rrggbb", for #ready, or "" if it can't be
// read: a quick view's strip above the page takes it (see scripts/changed.sh),
// so the two look like one panel. It's read from the page, rather than worked
// out by lib.js, as the theme stylesheet's colour depends on the appearance.
function notePagePanel() {
  const match = /^rgb\((\d+), (\d+), (\d+)\)$/.exec(getComputedStyle(document.documentElement).backgroundColor);
  return match ? "-" + match.slice(1, 4).map((c) => Number(c).toString(16).padStart(2, "0")).join("") : "";
}

// The opacity to show the web view at: 1 when sticky; in a quick view, the
// theme stylesheet's --opacity (see noteThemeStylesheet in lib.js), or 1
// without one.
function notePageOpacity(form) {
  if (form === "sticky") return 1;
  const value = parseFloat(getComputedStyle(document.documentElement).getPropertyValue("--opacity"));
  return isFinite(value) ? Math.round(Math.min(1, Math.max(0, value)) * 100) / 100 : 1;
}
