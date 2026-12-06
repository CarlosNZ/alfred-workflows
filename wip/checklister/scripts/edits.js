// Changes to a checklist: a note's text and its items (parseChecklist) to its
// new text. Plain functions with no file access and no ObjC, so
// dev/test-results.sh can check them against fixtures. Loaded with loadLib
// beside note-tasks.js, so only function declarations at the top level.

// The text with `item`'s box ticked (`done` true) or unticked, or null if
// it's already that way.
function tickChecklistItem(text, item, done) {
  return toggleNoteTask(text, item.line, done);
}

// The text without `item`, its nested items and continuation lines:
// { text, removed }, where `removed` is { at, lines }, the lines taken out and
// the line they started at, which put back give the text as it was. If a
// blank line or the start of the note comes before the item, the blank lines
// after it go too, so one gap is left where there were two.
function deleteChecklistItem(text, item) {
  const { lines, end } = checklistLines(text);
  const [first, last] = item.range;
  let count = last - first;
  if (first === 0 || checklistBlank(lines[first - 1]))
    while (first + count < lines.length && checklistBlank(lines[first + count])) count++;
  const removed = lines.splice(first, count);
  return { text: lines.join("\n") + end, removed: { at: first, lines: removed } };
}

// The text without the done items Clear done removes (checklistItemsToClear),
// each deleted as deleteChecklistItem deletes it, or null if there are none.
function clearDoneChecklistItems(text, items) {
  const cleared = checklistItemsToClear(items);
  const outermost = cleared.filter((item) => !cleared.some((outer) => outer !== item && outer.range[0] <= item.line && item.line < outer.range[1]));
  if (!outermost.length) return null;
  // From the bottom up, so each item's lines are still where the model says.
  for (const item of outermost.reverse()) text = deleteChecklistItem(text, item).text;
  return text;
}

// The done items Clear done removes: those with no open item inside them, so
// a done item with open items under it stays. Includes the done items inside
// another that goes.
function checklistItemsToClear(items) {
  return items.filter((item) => item.done && !items.some((inner) => !inner.done && item.range[0] <= inner.line && inner.line < item.range[1]));
}

// The text with every done item unticked, or null if that changes nothing.
// A box toggleNoteTask can't untick (its line has no bullet) stays ticked.
function untickAllChecklistItems(text, items) {
  let changed = text;
  for (const item of items) if (item.done) changed = toggleNoteTask(changed, item.line, false) || changed;
  return changed === text ? null : changed;
}

// The text with a task added for `itemText`, after the last task, or the
// outermost task it's inside, with that task's indent and bullet (numbered
// one on). In a note with no tasks, at the end, after a blank line unless the
// note ends with a list item (see "The actions" in dev/docs/editing.md). Null if that
// task's line has no bullet, as toggleNoteTask can't tick it either.
function addChecklistItem(text, items, itemText) {
  const { lines, end } = checklistLines(text);
  if (!items.length) {
    let last = lines.length - 1;
    while (last >= 0 && checklistBlank(lines[last])) last--;
    if (last < 0) return `- [ ] ${itemText}${end}`;
    const after = /^(?:[ \t]*>)*[ \t]*(?:[-*+]|\d{1,9}[.)])(?:[ \t]|$)/.test(lines[last]) ? [] : [""];
    lines.splice(last + 1, 0, ...after, `- [ ] ${itemText}`);
    return lines.join("\n") + end;
  }
  const lastItem = items[items.length - 1];
  const anchor = items.find((item) => item.range[0] <= lastItem.line && lastItem.line < item.range[1]);
  const match = /^((?:[ \t]*>)*[ \t]*)(?:([-*+])|(\d{1,9})([.)]))([ \t]+)\[/.exec(lines[anchor.line]);
  if (!match) return null;
  const bullet = match[2] || `${Number(match[3]) + 1}${match[4]}`;
  lines.splice(anchor.range[1], 0, `${match[1]}${bullet}${match[5]}[ ] ${itemText}`);
  return lines.join("\n") + end;
}

// The text's lines, without the empty one after a final newline, and that
// newline: { lines, end }, which lines.join("\n") + end puts back together.
function checklistLines(text) {
  const end = text.endsWith("\n") ? "\n" : "";
  return { lines: (end ? text.slice(0, -1) : text).split("\n"), end };
}

// A blank line, as checklistRange counts it: a line of only ">" markers is
// blank in a block quote.
function checklistBlank(line) {
  return /^[\s>]*$/.test(line);
}
