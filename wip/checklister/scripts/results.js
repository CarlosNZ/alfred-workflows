// Alfred's results for Checklister's two Script Filters, from checklists as
// data: plain functions with no file access and no ObjC, so
// dev/test-results.sh can check them against fixtures. Loaded with loadLib
// beside note-files.js (cleanInlineMarkdown), so only function declarations
// at the top level.

// The `checklists` results for `lists` ({ id, title, total, done }, in the
// order to show them), filtered by `query`. ↩ on a list passes its ID to
// `tasks` as the variable `list`, with an empty `arg`, so `tasks` opens with
// an empty query (see "Choosing a list" in DESIGN.md).
function listResults(lists, query) {
  const words = checklistWords(query);
  const rows = lists
    .filter((list) => checklistMatches(list.title, words))
    .map((list) => ({
      uid: list.id,
      title: list.title,
      subtitle: list.total ? `${list.done} of ${list.total} done` : "No items",
      arg: "",
      variables: { list: list.id },
      icon: { path: "icons/list.png" },
    }));
  if (rows.length) return rows;
  return [lists.length ? noMatchingListsResult() : noChecklistsResult()];
}

function noChecklistsResult() {
  return {
    title: "No checklists yet",
    subtitle: "A note with a task box (- [ ] …) is a checklist",
    valid: false,
    icon: { path: "icons/list.png" },
  };
}

function noMatchingListsResult() {
  return { title: "No matching checklists", valid: false, icon: { path: "icons/list.png" } };
}

// The `tasks` results for the checklist `list` ({ id, title, items }),
// filtered by `query`, and the order to keep in the variable `order` for the
// next run: { items, order }. `order` is that variable from the run before,
// or "" when `tasks` opens (see checklistOrder).
//
// Items whose own text has every word of the query come first, then those
// that need their heading's words too. A query that matches no item's own
// text puts an Add row first. Each item's `arg` names the list and the item
// for the actions, with `done` as shown, so ↩ pressed twice before the
// results rerun doesn't untick what it ticked. ⌥↩ deletes, and its subtitle
// says what goes with the item.
function itemResults(list, query, order = "") {
  const ordered = checklistOrder(list.items, order);
  const words = checklistWords(query);
  const own = [];
  const byHeading = [];
  for (const item of ordered.items) {
    const text = cleanInlineMarkdown(item.text);
    const heading = item.heading === null ? "" : cleanInlineMarkdown(item.heading);
    const arg = JSON.stringify({ list: list.id, uid: item.uid, text: item.text, done: item.done });
    const row = {
      uid: item.uid,
      title: text,
      subtitle: [heading, item.parent === null ? "" : cleanInlineMarkdown(item.parent)].filter(Boolean).join(" › "),
      arg,
      mods: { alt: { subtitle: deleteSubtitle(item), arg } },
      icon: { path: item.done ? "icons/done.png" : "icons/open.png" },
    };
    if (checklistMatches(text, words)) own.push(row);
    else if (checklistMatches(`${text}\n${heading}`, words)) byHeading.push(row);
  }
  const rows = own.concat(byHeading);
  const add = checklistAddText(list.items, query);
  if (add) rows.unshift(addItemResult(list, add));
  if (!list.items.length && !query.trim()) rows.push(emptyChecklistResult(list));
  return { items: rows, order: ordered.order };
}

// The text the Add row adds for `query`, or "" when there's no Add row: the
// query is blank, or some item's own text matches it. The action checks this
// again, so ↩ pressed twice before the results rerun adds the item once.
function checklistAddText(items, query) {
  const words = checklistWords(query);
  if (items.some((item) => checklistMatches(cleanInlineMarkdown(item.text), words))) return "";
  return query.trim();
}

function deleteSubtitle(item) {
  if (!item.nested) return "Delete";
  return `Delete, with ${item.nested} nested item${item.nested === 1 ? "" : "s"}`;
}

// The Add row: no `uid`, so the selection doesn't follow it, and nothing to
// delete.
function addItemResult(list, text) {
  return {
    title: `Add "${text}"`,
    subtitle: `To ${list.title}`,
    arg: JSON.stringify({ list: list.id, add: text }),
    mods: { alt: { valid: false } },
    icon: { path: "icons/add.png" },
  };
}

function emptyChecklistResult(list) {
  return {
    title: `${list.title} has no items`,
    subtitle: "Type an item to add it",
    valid: false,
    icon: { path: "icons/add.png" },
  };
}

// The items in the order to show them, and that order for the next run:
// { items, order }. With no `order`, open items come first, then done ones,
// each in document order. Otherwise the order is kept, so a ticked item stays
// where it is (see "What Alfred does on a rerun" in DESIGN.md), and an item
// that wasn't there goes after those that were open when `tasks` opened.
//
// `order` is the items' uids, the open ones then the done ones as they were
// when `tasks` opened, separated by "|", each list joined with ",". The uids
// of items that have gone stay in it, so an item put back returns to its
// place.
function checklistOrder(items, order) {
  const uids = (list) => list.map((item) => item.uid);
  if (!order) {
    const open = items.filter((item) => !item.done);
    const done = items.filter((item) => item.done);
    return { items: open.concat(done), order: `${uids(open).join(",")}|${uids(done).join(",")}` };
  }
  const [first, second] = order.split("|").concat([""]).map((part) => (part ? part.split(",") : []));
  const known = new Set(first.concat(second));
  const fresh = items.filter((item) => !known.has(item.uid));
  const byUid = new Map(items.map((item) => [item.uid, item]));
  const pick = (list) => list.filter((uid) => byUid.has(uid)).map((uid) => byUid.get(uid));
  const open = first.concat(uids(fresh));
  return { items: pick(first).concat(fresh, pick(second)), order: `${open.join(",")}|${second.join(",")}` };
}

// The query's words, folded for matching (see checklistFold).
function checklistWords(query) {
  return checklistFold(query).split(/\s+/).filter(Boolean);
}

function checklistMatches(text, words) {
  const folded = checklistFold(text);
  return words.every((word) => folded.includes(word));
}

// Lower case without accents, so "cafe" finds "Café", as Scratch'n'Stick
// searches.
function checklistFold(text) {
  return text.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
}
