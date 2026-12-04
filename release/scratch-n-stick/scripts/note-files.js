// Notes as files: note IDs, filenames, which file is a note's, and titles.
// Shared by Scratch'n'Stick and Checklister, which must agree on them exactly,
// as Checklister finds and saves Scratch'n'Stick's notes. See "Note IDs and
// filenames" and "Titles and previews" in Scratch'n'Stick's
// dev/docs/storage.md.
//
// Loaded in JXA with loadLib, beside text-rules.js (for splitTitleLine), so
// only function declarations at the top level are seen by other files (a
// top-level const stays private to this one), and no regular expression
// lookbehind (macOS 12's JavaScriptCore can't parse it).

ObjC.import("Foundation");

const NOTE_EXTENSION = ".md";
const TITLE_MAX_LENGTH = 80;
const PREVIEW_MAX_LENGTH = 100;
const UNTITLED = "Untitled";

// ---------------------------------------------------------------------------
// Note IDs and filenames

const PREFIXED_NOTE_ID = /^\d{8}-\d{6}(-\d+)?$/;
const PREFIXED_NOTE_STEM = /^(\d{8}-\d{6}(?:-\d+)?)(?: [\s\S]*)?$/;

// The longest title in a note's filename, in characters, and the longest
// filename, in UTF-8 bytes, that APFS and HFS+ allow.
const FILE_NAME_TITLE_LENGTH = 60;
const FILE_NAME_MAX_BYTES = 255;

function formatNoteId(date) {
  const pad = (n) => String(n).padStart(2, "0");
  return (
    `${date.getFullYear()}${pad(date.getMonth() + 1)}${pad(date.getDate())}` +
    `-${pad(date.getHours())}${pad(date.getMinutes())}${pad(date.getSeconds())}`
  );
}

// Whether `id` can name a note: a single, non-hidden filename component. IDs
// arrive as script arguments, so this keeps them inside the notes folder.
function isNoteId(id) {
  return typeof id === "string" && id.length > 0 && id.length <= 250 && !/[/\0]/.test(id) && !id.startsWith(".");
}

// The note ID for a filename in the notes folder, or null if it isn't a note:
// the timestamp of a prefixed name, or the whole name without `.md`.
function noteIdFromFileName(name) {
  if (name.startsWith(".") || name.slice(-NOTE_EXTENSION.length).toLowerCase() !== NOTE_EXTENSION) return null;
  const stem = name.slice(0, -NOTE_EXTENSION.length);
  const prefixed = PREFIXED_NOTE_STEM.exec(stem);
  const id = prefixed ? prefixed[1] : stem;
  return isNoteId(id) ? id : null;
}

// Whether a note with this ID is named by the workflow, and so renamed to
// follow its title.
function isPrefixedNoteId(id) {
  return PREFIXED_NOTE_ID.test(id);
}

// The filename a note with a prefixed ID has for its text: `<id> <title>.md`,
// or `<id>.md` if the text has no title, with the title made safe and cut to
// fit (see "Note IDs and filenames" in Scratch'n'Stick's dev/docs/storage.md).
function noteFileName(id, text) {
  const fullTitle = noteSummaryOrUntitled(text).title;
  const title =
    fullTitle === null
      ? ""
      : truncateText(fullTitle, FILE_NAME_TITLE_LENGTH)
          .replace(/[/:]/g, "-")
          .replace(/[\u0000-\u001f\u007f]/g, "")
          .replace(/\s+/g, " ")
          .trim()
          .normalize("NFC");
  if (!title) return plainNoteFileName(id);
  const bytes = (s) => $(s).lengthOfBytesUsingEncoding($.NSUTF8StringEncoding);
  let length = graphemes(title).length;
  let name = `${id} ${title}${NOTE_EXTENSION}`;
  while (bytes(name) > FILE_NAME_MAX_BYTES && length > 1) {
    length--;
    name = `${id} ${truncateText(title, length)}${NOTE_EXTENSION}`;
  }
  return name;
}

// The filename of a note whose ID is its whole name: one added by hand, or a
// prefixed note before it has a title.
function plainNoteFileName(id) {
  return `${id}${NOTE_EXTENSION}`;
}

// ---------------------------------------------------------------------------
// Which file is a note's
//
// `names` is the notes folder's entries, folderNames(folder) by default.

// The names in `names` of the files with this ID: in any extension case
// (Notes.MD), any Unicode normalization (a filename may be decomposed), and
// for a prefixed ID, with any title.
function noteFileNamesFor(folder, id, names = folderNames(folder)) {
  const wanted = id.normalize("NFC");
  return names.filter((name) => {
    const candidate = noteIdFromFileName(name);
    return candidate !== null && candidate.normalize("NFC") === wanted;
  });
}

// The note's filename as it is on disk, or plainNoteFileName(id) if it
// doesn't exist.
function noteFileNameFor(folder, id) {
  const names = noteFileNamesFor(folder, id);
  if (names.length === 0) return plainNoteFileName(id);
  return names.length === 1 ? names[0] : noteOwnerFileName(folder, id, names);
}

// Which of several files with one ID is the note's file: the one named as the
// workflow names the note, then the shortest name, then the first by name
// (see Copies in "Note IDs and filenames" in Scratch'n'Stick's
// dev/docs/storage.md).
function noteOwnerFileName(folder, id, names) {
  const own = (name) => {
    if (!isPrefixedNoteId(id)) return name === plainNoteFileName(id);
    const text = readText(`${folder}/${name}`);
    return text !== null && sameFileName(noteFileName(id, text), name);
  };
  return names
    .map((name) => ({ name, rank: own(name) ? 0 : 1 }))
    .sort(
      (a, b) => a.rank - b.rank || a.name.length - b.name.length || (a.name < b.name ? -1 : a.name > b.name ? 1 : 0),
    )[0].name;
}

// The notes' files in `names`, as { id, name } in the order the IDs first
// appear: only the note's own file of several with one prefixed ID, and every
// file of several named by hand with one ID.
function noteFilesIn(folder, names = folderNames(folder)) {
  const groups = new Map();
  for (const name of names) {
    const id = noteIdFromFileName(name);
    if (id === null) continue;
    const key = id.normalize("NFC");
    if (groups.has(key)) groups.get(key)[1].push(name);
    else groups.set(key, [id, [name]]);
  }
  const files = [];
  for (const [id, group] of groups.values()) {
    const listed = isPrefixedNoteId(id) && group.length > 1 ? [noteOwnerFileName(folder, id, group)] : group;
    for (const name of listed) files.push({ id, name });
  }
  return files;
}

// Whether two names are the same, whatever their Unicode normalization: an
// HFS+ volume gives names back decomposed, however they were written.
function sameFileName(a, b) {
  return a.normalize("NFC") === b.normalize("NFC");
}

// ---------------------------------------------------------------------------
// Files

// The file's text as UTF-8, falling back to the encoding Foundation detects;
// null if it's missing or unreadable.
function readText(path) {
  let text = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null);
  if (text.isNil()) text = $.NSString.stringWithContentsOfFileUsedEncodingError(path, null, null);
  return text.isNil() ? null : text.js;
}

// The names of the items in a folder, or [] if it can't be read.
function folderNames(folder) {
  const entries = $.NSFileManager.defaultManager.contentsOfDirectoryAtPathError(folder, null);
  return entries.isNil() ? [] : ObjC.deepUnwrap(entries);
}

// ---------------------------------------------------------------------------
// Titles

// A note's title and preview, as plain text, from its Markdown: the first line
// with any text once cleaned (cleanMarkdownLine), or "Untitled", and the lines
// after it, joined. A single long line is split between them (splitTitleLine).
// Both are cut on whole characters. See "Titles and previews" in
// Scratch'n'Stick's dev/docs/storage.md.
function noteSummary(text, options) {
  const summary = noteSummaryOrUntitled(text, options);
  return { title: summary.title === null ? UNTITLED : summary.title, preview: summary.preview };
}

// As noteSummary, with a null title when the text has none, so a note that
// starts "Untitled" can be told from one without a title.
function noteSummaryOrUntitled(text, { titleLength = TITLE_MAX_LENGTH, previewLength = PREVIEW_MAX_LENGTH } = {}) {
  let title = null;
  let titleIsHeading = false;
  let preview = "";
  let previewCount = 0;
  let previous = null;
  for (const raw of markdownBodyLines(text)) {
    const line = cleanMarkdownLine(raw);
    if (!line.text) continue;
    if (title === null) {
      title = line.text;
      titleIsHeading = line.isHeading;
      continue;
    }
    let separator = " ";
    if (previous === null) separator = "";
    else if (line.isHeading) separator = " | ";
    else if (previous.isHeading) separator = ": ";
    else if (line.isList && previous.isList) separator = ", ";
    preview += separator + line.text;
    previous = line;
    previewCount += graphemes(separator + line.text).length;
    if (previewCount > previewLength) break;
  }
  const split = title !== null && previous === null && !titleIsHeading ? splitTitleLine(title) : null;
  if (split) ({ title, rest: preview } = split);
  return {
    title: title === null ? null : truncateText(title, titleLength),
    preview: truncateText(preview, previewLength),
  };
}

// The text's lines, without a leading YAML front matter block: a first line of
// `---`, a `key:` line next, and a closing `---` or `...` line.
function markdownBodyLines(text) {
  const lines = text.replace(/\r\n?/g, "\n").split("\n");
  if (lines.length > 2 && lines[0].trim() === "---" && /^[\w-]+\s*:/.test(lines[1])) {
    for (let i = 2; i < lines.length; i++) {
      const line = lines[i].trim();
      if (line === "---" || line === "...") return lines.slice(i + 1);
    }
  }
  return lines;
}

// A line that's a whole link reference definition: `[name]: address`, the
// address optionally in <…>, then optionally a title in "…", '…' or (…), and
// nothing else. Anything more after the address makes it ordinary text.
const LINK_DEFINITION = /^\[[^\]]+\]:\s*(<[^>]*>|\S+)(\s+("[^"]*"|'[^']*'|\([^)]*\)))?$/;

// One line of Markdown as plain text: { text, isList, isHeading }. Removes
// block markers (heading #s, > quotes, list bullets and numbers, task boxes)
// and inline markup (emphasis, code, links and images, escapes). Code fence
// lines, thematic breaks, setext underlines and link reference definitions
// (`[name]: address`, with an optional quoted title, which a rendered note
// doesn't show) become empty. Only # headings count as headings: a setext
// heading's text comes before its underline.
function cleanMarkdownLine(line) {
  let s = line.trim();
  if (/^(```|~~~)/.test(s) || /^([-*_])(\s*\1){2,}$/.test(s) || /^=+$/.test(s) || LINK_DEFINITION.test(s)) {
    return { text: "", isList: false, isHeading: false };
  }
  s = s.replace(/^(>\s?)+/, "");
  const isHeading = /^#{1,6}(\s+|$)/.test(s);
  if (isHeading) s = s.replace(/^#{1,6}(\s+|$)/, "").replace(/\s+#+$/, "");
  let isList = false;
  const bullet = s.match(/^([-*+]|\d{1,9}[.)])(\s+|$)/);
  if (bullet) {
    isList = true;
    s = s.slice(bullet[0].length);
  }
  const task = s.match(/^\[[ xX]\](\s+|$)/);
  if (task) {
    isList = true;
    s = s.slice(task[0].length);
  }
  return { text: cleanInlineMarkdown(s).replace(/\s+/g, " ").trim(), isList, isHeading };
}

function cleanInlineMarkdown(s) {
  return s
    .replace(/!\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/\[([^\]]+)\]\([^)]*\)/g, "$1")
    .replace(/!?\[([^\]]+)\]\[[^\]]*\]/g, "$1")
    .replace(/<((?:https?|mailto):[^>\s]+)>/g, "$1")
    .replace(/`([^`]+)`/g, "$1")
    .replace(/\*\*(\S(?:.*?\S)?)\*\*/g, "$1")
    .replace(/~~(\S(?:.*?\S)?)~~/g, "$1")
    .replace(/(^|\W)__(\S(?:.*?\S)?)__(?=\W|$)/g, "$1$2")
    .replace(/(^|[^\w*])\*(\S(?:.*?\S)?)\*(?=[^\w*]|$)/g, "$1$2")
    .replace(/(^|\W)_(\S(?:.*?\S)?)_(?=\W|$)/g, "$1$2")
    .replace(/\\([\\`*_{}[\]()#+\-.!~>|])/g, "$1");
}

// `text` cut to at most `maxLength` characters, counting what a reader sees
// as one character (an emoji with modifiers, a letter with combining accents,
// a flag) as one, and never splitting one. A cut text ends with "…", which
// counts towards the length.
function truncateText(text, maxLength) {
  const characters = graphemes(text);
  if (characters.length <= maxLength) return text;
  return (
    characters
      .slice(0, Math.max(maxLength - 1, 0))
      .join("")
      .replace(/[\s,;:·|]+$/, "") + "…"
  );
}

let graphemeSegmenter = null;

// The text split into grapheme clusters. Falls back to code points where
// Intl.Segmenter is missing.
function graphemes(text) {
  if (typeof Intl === "undefined" || typeof Intl.Segmenter !== "function") return Array.from(text);
  if (!graphemeSegmenter) graphemeSegmenter = new Intl.Segmenter(undefined, { granularity: "grapheme" });
  return Array.from(graphemeSegmenter.segment(text), (part) => part.segment);
}
