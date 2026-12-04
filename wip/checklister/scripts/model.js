// A note's checklist as data: its task boxes, found as Scratch'n'Stick's
// Preview finds them (note-tasks.js). Plain functions with no file access and
// no ObjC, so dev/test-results.sh can check them against fixtures. Loaded with
// loadLib beside note-files.js (markdownBodyLines), so only function
// declarations at the top level.

// The task boxes of a note's `text`, in document order, parsed with `md`,
// noteTaskParser(markdownit). Each item is:
//
//   text      its paragraph after the box, raw Markdown, lines joined with a
//             space as Preview shows them
//   done      whether the box is ticked
//   line      the box's line (from 0), which toggleNoteTask takes
//   range     [first, end) of the item's lines, with its nested items and
//             continuation lines but not the blank lines after it
//   depth     how many list items it's inside, 0 at the top level
//   nested    how many list items are inside it, task or not
//   parent    the text of the list item it's inside, task or not, or null
//   heading   the text of the nearest heading above it, or null; null too
//             under a heading that's the note's title, its first block
//             after any front matter, as that isn't a section
//   uid       for Alfred: a hash of heading, parent and text, so it survives
//             ticking and lines moving, numbered when that repeats
function parseChecklist(text, md) {
  const lines = text.split("\n");
  const tokens = md.parse(text, {});
  const items = [];
  const within = [];
  const open = [];
  const bodyStart = lines.length - markdownBodyLines(text).length;
  const firstBlock = tokens.find((token) => token.map && token.map[0] >= bodyStart);
  let heading = null;
  for (let i = 0; i < tokens.length; i++) {
    const token = tokens[i];
    if (token.type === "heading_open") {
      heading = token === firstBlock ? null : checklistText(tokens[i + 1].content);
    } else if (token.type === "list_item_open") {
      const task = token.meta && token.meta.task;
      const paragraph = tokens[i + 1].type === "paragraph_open" ? tokens[i + 2].content : "";
      const own = checklistText(task ? paragraph.replace(/^\[[ xX]\] /, "") : paragraph);
      for (const outer of open) if (outer) outer.nested++;
      let item = null;
      if (task) {
        item = {
          text: own,
          done: task.done,
          line: task.line,
          range: checklistRange(lines, token.map),
          depth: within.length,
          nested: 0,
          parent: within.length ? within[within.length - 1] || null : null,
          heading,
        };
        items.push(item);
      }
      within.push(own);
      open.push(item);
    } else if (token.type === "list_item_close") {
      within.pop();
      open.pop();
    }
  }
  const seen = {};
  for (const item of items) {
    const hash = checklistHash([item.heading, item.parent, item.text].join("\u0000"));
    seen[hash] = (seen[hash] || 0) + 1;
    item.uid = seen[hash] === 1 ? hash : `${hash}-${seen[hash]}`;
  }
  return items;
}

// A paragraph or heading's source as one line: its lines trimmed and joined
// with a space.
function checklistText(source) {
  return source
    .split("\n")
    .map((line) => line.trim())
    .join(" ");
}

// markdown-it's [first, end) lines for a list item, without the blank lines
// it takes in after the item. A line of only ">" markers is blank in a block
// quote.
function checklistRange(lines, [first, end]) {
  while (end > first + 1 && /^[\s>]*$/.test(lines[end - 1])) end--;
  return [first, end];
}

// A short hash of `text` (32-bit FNV-1a, in base 36).
function checklistHash(text) {
  let hash = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) hash = Math.imul(hash ^ text.charCodeAt(i), 0x01000193);
  return (hash >>> 0).toString(36);
}
