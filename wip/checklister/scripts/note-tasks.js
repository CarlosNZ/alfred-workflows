// Task boxes in Markdown notes: which lines are tasks, and ticking one. Shared
// by Scratch'n'Stick, whose Preview draws and ticks the boxes, and
// Checklister, which must agree with it exactly. See "Ticking task boxes" in
// Scratch'n'Stick's dev/docs/view-mode.md.
//
// Loaded in JXA with loadLib and inlined into Scratch'n'Stick's Preview page,
// so only function declarations at the top level (loadLib's eval keeps a
// top-level const private to this file), and no regular expression lookbehind
// (macOS 12's JavaScriptCore can't parse it).

// A markdown-it parser for notes, with task boxes: CommonMark with tables and
// strikethrough, raw HTML escaped, and bare URLs as links. These options
// decide which lines are list items (raw HTML blocks would take in the lines
// after them), so everything that finds task boxes parses with this.
function noteTaskParser(markdownit) {
  const md = markdownit({ html: false, linkify: true, typographer: false });
  md.core.ruler.after("inline", "note_tasks", noteTaskRule);
  return md;
}

// A core rule, after `inline`: a list item whose paragraph starts with "[ ] ",
// "[x] " or "[X] " gets a checkbox in place of that, carrying the paragraph's
// first source line (`map`), which is the line toggleNoteTask ticks. The list
// item's token records the task as `meta.task`, { done, line }, for code that
// reads the parsed tokens rather than the HTML.
function noteTaskRule(state) {
  const tokens = state.tokens;
  for (let i = 2; i < tokens.length; i++) {
    const inline = tokens[i];
    if (inline.type !== "inline" || tokens[i - 1].type !== "paragraph_open" || tokens[i - 2].type !== "list_item_open")
      continue;
    const match = /^\[([ xX])\] /.exec(inline.content);
    const first = inline.children && inline.children[0];
    if (!match || !inline.map || !first || first.type !== "text" || !first.content.startsWith(match[0])) continue;
    const done = match[1] !== " ";
    tokens[i - 2].meta = Object.assign({}, tokens[i - 2].meta, { task: { done, line: inline.map[0] } });
    first.content = first.content.slice(match[0].length);
    const box = new state.Token("html_inline", "", 0);
    box.content = `<input type="checkbox" data-line="${inline.map[0]}"${done ? " checked" : ""}>`;
    inline.children.unshift(box);
    tokens[i - 2].attrJoin("class", done ? "task done" : "task");
  }
}

// A task box's line in a note: optional block quote markers and indent, a
// bullet or number, then the box, in groups: the text before the box's mark,
// the mark (" ", "x" or "X"), and the "]" with the space or tab after it.
// noteTaskRule is stricter, so a line it gives a box always matches.
function noteTaskLine() {
  return /^((?:[ \t]*>)*[ \t]*(?:[-*+]|\d{1,9}[.)])[ \t]+\[)([ xX])(\][ \t])/;
}

// The note's `text` with the task box on line `line` (counting from 0)
// ticked (`done` true) or unticked, or null if that line isn't a task box in
// the other state.
function toggleNoteTask(text, line, done) {
  const lines = text.split("\n");
  const match = Number.isInteger(line) && line >= 0 && line < lines.length ? noteTaskLine().exec(lines[line]) : null;
  if (!match || (match[2] !== " ") === done) return null;
  lines[line] = `${match[1]}${done ? "x" : " "}${match[3]}${lines[line].slice(match[0].length)}`;
  return lines.join("\n");
}
