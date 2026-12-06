// Alfred's results for Checklister's two Script Filters, from checklists as
// data: plain functions with no file access and no ObjC, so
// dev/test-results.sh can check them against fixtures. Loaded with loadLib
// beside note-files.js (cleanInlineMarkdown) and edits.js
// (checklistItemsToClear), so only function declarations at the top level.

// The `checklists` results for `lists` ({ id, title, total, done, icon }, in
// the order to show them; `icon` is a path, or null for the list icon), all of
// them: Alfred filters them by the query (see "Filtering the lists" in
// dev/docs/results.md). ↩ on a list passes its ID to `tasks` as the variable `list`,
// with an empty `arg`, so `tasks` opens with an empty query (see "Choosing a
// list" in dev/docs/results.md). ⌘↩ passes its ID as the `arg`
// for Scratch'n'Stick's `stick` trigger, unless `cantStick` says why it can't
// (cantStickReason). ⌥↩ marks it as not a checklist, with mark.js's `arg`,
// only where Scratch'n'Stick can stick it: only Scratch'n'Stick's menu marks
// a note as a checklist again, and it shows only the notes in its folder.
// With `snsUpdate` (snsUpdateNeeded), the update row comes first. `dark`
// says whether Alfred's theme is dark (alfredThemeIsDark), for greyIcon.
function listResults(lists, cantStick, snsUpdate = null, dark = false) {
  const rows = lists.length ? lists.map((list) => listResult(list, cantStick, dark)) : [noChecklistsResult(dark)];
  if (snsUpdate) rows.unshift(snsUpdateResult(snsUpdate));
  return rows;
}

function listResult(list, cantStick, dark) {
  return {
    uid: list.id,
    title: list.title,
    subtitle: list.total ? `${list.done} of ${list.total} completed` : "No tasks",
    arg: "",
    variables: { list: list.id },
    mods: {
      cmd: cantStick ? { subtitle: cantStick, valid: false } : { subtitle: "Stick to the desktop", arg: list.id },
      alt: cantStick
        ? { subtitle: "Can only exclude a list when it's in Scratch'n'Stick's notes folder", valid: false }
        : { subtitle: "Not a checklist — exclude this note", arg: `off ${list.id}` },
    },
    icon: { path: list.icon || greyIcon("list", dark) },
  };
}

// The row saying the installed Scratch'n'Stick ({ version, icon }) needs
// updating (see "Scratch'n'Stick versions" in
// dev/docs/scratch-n-stick.md). Its variable `open` sends ↩
// through the Conditional after `checklists` to Scratch'n'Stick's download
// page, rather than on to `tasks`. No `uid`, so the selection doesn't follow
// it.
function snsUpdateResult(update) {
  return {
    title: "Scratch'n'Stick needs updating",
    subtitle: `Version ${update.version} is not compatible with Checklister. ↩ Get the latest`,
    arg: "",
    variables: { open: "sns-update" },
    mods: { cmd: { valid: false }, alt: { valid: false } },
    icon: { path: update.icon },
  };
}

function noChecklistsResult(dark = false) {
  return {
    title: "No checklists yet",
    subtitle: "Any note with a task box (- [ ] …) is a checklist",
    valid: false,
    icon: { path: greyIcon("no-lists", dark) },
  };
}

// The `tasks` results for the checklist `list` ({ id, title, items }),
// filtered by `query`, and the order to keep in the variable `order` for the
// next run: { items, order }. `order` is that variable from the run before,
// or "" when `tasks` opens, and `doneOrder` the `done_order` setting (see
// checklistOrder). `dark` is as for listResults.
//
// Items whose own text has every word of the query come first, then those
// that need their heading's words too. A query that matches no item's own
// text puts an Add row first, and with no query, Untick all and Clear done go
// last (doneItemsResults). Each item's `arg` names the list and the item
// for the actions, with `done` as shown, so ↩ pressed twice before the
// results rerun doesn't untick what it ticked. ⌥↩ deletes, and its subtitle
// says what goes with the item.
//
// In the orders that keep items under their parents, an empty query shows
// the tree: each title indented once for each task row it's under, and the
// subtitle leaving out a parent that's one of those rows (see "Where done
// items go" in dev/docs/results.md).
function itemResults(list, query, order = "", doneOrder = "last", dark = false) {
  const parents = checklistTaskParents(list.items);
  const ordered = checklistOrder(list.items, order, doneOrder, parents);
  const words = checklistWords(query);
  const tree = doneOrder !== "last" && !words.length;
  const own = [];
  const byHeading = [];
  for (const item of ordered.items) {
    const text = cleanInlineMarkdown(item.text);
    const heading = item.heading === null ? "" : cleanInlineMarkdown(item.heading);
    const arg = JSON.stringify({ list: list.id, uid: item.uid, text: item.text, done: item.done });
    let depth = 0;
    for (let above = parents.get(item); above; above = parents.get(above)) depth++;
    const parentRow = tree && depth > 0 && parents.get(item).depth === item.depth - 1;
    const row = {
      uid: item.uid,
      title: tree ? "› ".repeat(depth) + text : text,
      subtitle: [heading, item.parent === null || parentRow ? "" : cleanInlineMarkdown(item.parent)].filter(Boolean).join(" › "),
      arg,
      mods: { alt: { subtitle: deleteSubtitle(item), arg } },
      icon: { path: item.done ? "icons/done.png" : greyIcon("open", dark) },
    };
    if (checklistMatches(text, words)) own.push(row);
    else if (checklistMatches(`${text}\n${heading}`, words)) byHeading.push(row);
  }
  const rows = own.concat(byHeading);
  const add = checklistAddText(list.items, query);
  if (add) rows.unshift(addItemResult(list, add));
  if (!query.trim()) {
    if (!list.items.length) rows.push(emptyChecklistResult(list));
    rows.push(...doneItemsResults(list));
  }
  return { items: rows, order: ordered.order };
}

// The path of a grey icon, in the version for a dark theme or a light one:
// one opaque grey vanishes against a translucent theme's backdrop of the same
// brightness (see "The result icons" in dev/docs/icons.md).
function greyIcon(name, dark) {
  return `icons/${name}-${dark ? "dark" : "light"}.png`;
}

// Untick all and Clear done, last in `tasks` with no query, so ↑ from the
// first result reaches them. Each shows only when it acts on two items or
// more, as for one, ↩ or ⌥↩ on that item does the same. Their `arg` names
// the action, which works on the items done when it runs. No `uid`, so the
// selection doesn't follow them, and nothing to delete.
function doneItemsResults(list) {
  const done = list.items.filter((item) => item.done).length;
  const cleared = checklistItemsToClear(list.items).length;
  const rows = [];
  if (done > 1) {
    rows.push({
      title: "Untick all",
      subtitle: `${done} completed tasks`,
      arg: JSON.stringify({ list: list.id, untick: true }),
      mods: { alt: { valid: false } },
      icon: { path: "icons/untick.png" },
    });
  }
  if (cleared > 1) {
    const kept = done - cleared;
    rows.push({
      title: `Clear ${cleared} completed tasks`,
      subtitle: kept ? `Keeps ${kept} with open tasks under ${kept === 1 ? "it" : "them"}` : `Deletes them from ${list.title}`,
      arg: JSON.stringify({ list: list.id, clear: true }),
      mods: { alt: { valid: false } },
      icon: { path: "icons/clear.png" },
    });
  }
  return rows;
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
  return `Delete, with ${item.nested} nested task${item.nested === 1 ? "" : "s"}`;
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
    title: `${list.title} has no tasks`,
    subtitle: "Type something to add a task",
    valid: false,
    icon: { path: "icons/add.png" },
  };
}

// The items in the order to show them, and that order for the next run:
// { items, order }. `doneOrder` is one of the `done_order` setting's values
// (see "Where done items go" in dev/docs/results.md):
//
//   last       open items, then done ones, each in document order
//   section    in each section, and under each item, open items then done
//              ones, a done item with open items under it counting as open
//   document   document order
//
// Each run sorts by whether items were done when `tasks` opened, not as they
// are, so the order stays as it was while the results show and a ticked item
// stays where it is (see "Keeping the list and the order" in
// dev/docs/rerun.md). An item
// that wasn't there then counts as open. `order` is "done:" and the uids of
// the items done then, joined with ","; the uids of items that have gone stay
// in it, so an item put back keeps its place. `parents` is
// checklistTaskParents(items).
function checklistOrder(items, order, doneOrder, parents) {
  const wasDone = new Set(order ? order.slice("done:".length).split(",").filter(Boolean) : items.filter((item) => item.done).map((item) => item.uid));
  const done = (item) => wasDone.has(item.uid);
  let sorted = items;
  if (doneOrder === "section") sorted = checklistSectionOrder(items, done, parents);
  else if (doneOrder !== "document") sorted = items.filter((item) => !done(item)).concat(items.filter(done));
  return { items: sorted, order: `done:${[...wasDone].join(",")}` };
}

// The items in sections, each section's tree with open items before done
// ones at every level. A section is a run of top-level items under one
// heading; items before the first heading are one too.
function checklistSectionOrder(items, done, parents) {
  const children = new Map(items.map((item) => [item, []]));
  const roots = [];
  for (const item of items) (parents.get(item) ? children.get(parents.get(item)) : roots).push(item);
  const finished = (item) => done(item) && children.get(item).every(finished);
  const sorted = [];
  const place = (siblings) => {
    for (const item of siblings.filter((sibling) => !finished(sibling)).concat(siblings.filter(finished))) {
      sorted.push(item);
      place(children.get(item));
    }
  };
  let section = [];
  for (const root of roots) {
    if (section.length && root.heading !== section[0].heading) {
      place(section);
      section = [];
    }
    section.push(root);
  }
  place(section);
  return sorted;
}

// Each item's nearest task outside it (the item whose range holds its
// line), or null: a Map from item to item. A list item with no box between
// them is passed over, as it isn't a row.
function checklistTaskParents(items) {
  const parents = new Map();
  const outer = [];
  for (const item of items) {
    while (outer.length && item.line >= outer[outer.length - 1].range[1]) outer.pop();
    parents.set(item, outer.length ? outer[outer.length - 1] : null);
    outer.push(item);
  }
  return parents;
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
