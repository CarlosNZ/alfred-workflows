// Alfred's results for Checklister's Script Filters, from checklists as
// data: plain functions with no file access and no ObjC, so
// dev/test-results.sh can check them against fixtures. Loaded with loadLib
// beside note-files.js (cleanInlineMarkdown) and edits.js
// (checklistItemsToClear), so only function declarations at the top level.

// The `checklists` results for `lists` ({ id, title, path, text, total,
// done, icon }, in the order to show them; `icon` is a path, or null for the
// list icon), all of them: Alfred filters them by the query (see "Filtering
// the lists" in dev/docs/results.md). ↩ on a list passes its ID to `tasks` as
// the variable `list`, with an empty `arg`, so `tasks` opens with an empty
// query (see "Choosing a list" in dev/docs/results.md). ⌘↩ sticks it or
// opens it (listOpenMod). ⌥↩ marks it as not a checklist, with mark.js's
// `arg`, only where Scratch'n'Stick can stick it: only Scratch'n'Stick's menu
// marks a note as a checklist again, and it shows only the notes in its
// folder. ⌃↩ passes its file to Reveal in Finder. With `snsUpdate`
// (snsUpdateNeeded), the update row comes first.
//
// `setup` is what filter.js found about the notes folder and
// Scratch'n'Stick, for these keys and the row saying there are no lists:
// { cantStick: cantStickReason's answer, openWith: the name of the default
// app for notes, or null, defaultFolder: isDefaultNotesFolder's answer }.
// `dark` says whether Alfred's theme is dark (alfredThemeIsDark), for
// greyIcon.
function listResults(lists, setup, snsUpdate = null, dark = false) {
  const rows = lists.length ? lists.map((list) => listResult(list, setup, dark)) : [noChecklistsResult(setup, dark)];
  if (snsUpdate) rows.unshift(snsUpdateResult(snsUpdate));
  return rows;
}

function listResult(list, setup, dark) {
  const cantExclude = {
    "no-sns": "Excluding a list needs the Scratch'n'Stick workflow",
    "other-folder": "Can only exclude a list when it's in Scratch'n'Stick's notes folder",
  }[setup.cantStick];
  return {
    uid: list.id,
    title: list.title,
    subtitle: list.total ? `${list.done} of ${list.total} completed` : "No tasks",
    arg: "",
    variables: { list: list.id },
    quicklookurl: list.path,
    text: { copy: list.text, largetype: list.text },
    mods: {
      cmd: listOpenMod(list, setup),
      alt: cantExclude ? { subtitle: cantExclude, valid: false } : { subtitle: "Not a checklist — exclude this note", arg: `off ${list.id}` },
      ctrl: { subtitle: "Reveal in Finder", arg: list.path },
    },
    icon: { path: list.icon || greyIcon("list", dark) },
  };
}

// ⌘ on a list's row or on one of its tasks: sticks the list to the desktop
// through Scratch'n'Stick's `stick` trigger, with its ID, or where that can't
// be done (setup.cantStick), opens its file in the default app. The variable
// `cmd` tells the Conditional after the Script Filters which.
function listOpenMod(list, setup) {
  if (!setup.cantStick) return { subtitle: "Stick to the desktop", arg: list.id, variables: { cmd: "stick" } };
  return { subtitle: setup.openWith ? `Open in ${setup.openWith}` : "Open the note", arg: list.path, variables: { cmd: "open" } };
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
    mods: { cmd: { valid: false }, alt: { valid: false }, ctrl: { valid: false } },
    icon: { path: update.icon },
  };
}

// With `setup.defaultFolder`, there's no notes folder to look in but
// Checklister's own, so the subtitle says where to choose one.
function noChecklistsResult(setup, dark = false) {
  return {
    title: "No checklists yet",
    subtitle: setup.defaultFolder ? "Choose your notes folder in the workflow's Configuration" : "Any note with a task box (- [ ] …) is a checklist",
    valid: false,
    icon: { path: greyIcon("no-lists", dark) },
  };
}

// The rows of the "Add to Checklist" Universal Action for `text`, one for
// each of `lists` ({ id, title, path, items, icon }, in `checklists`' order
// and with its icons), which Alfred filters by title, as in `checklists`. The
// title is the list's, as Alfred cuts a title at a line break, and the text is
// added as one line, as an item is one line. ↩ passes action.js the list and
// the text; a list that already has the text as an item (checklistAddText)
// says so and does nothing. `setup` and `dark` are as for listResults.
function addToListResults(lists, text, setup, dark = false) {
  if (!lists.length) return [noChecklistsResult(setup, dark)];
  const line = text.trim().replace(/\s+/g, " ");
  return lists.map((list) => {
    const add = checklistAddText(list.items, line);
    const row = { uid: list.id, title: list.title, quicklookurl: list.path, icon: { path: list.icon || greyIcon("list", dark) } };
    if (!add) return { ...row, subtitle: `"${line}" is already on this list`, valid: false };
    return {
      ...row,
      subtitle: `Add "${add}"`,
      arg: JSON.stringify({ list: list.id, add }),
      mods: { cmd: { valid: false }, alt: { valid: false }, ctrl: { valid: false } },
    };
  });
}

// The `tasks` results for the checklist `list` ({ id, title, items }),
// filtered by `query`, and the order to keep in the variable `order` for the
// next run: { items, order }. `order` is that variable from the run before,
// or "" when `tasks` opens, and `doneOrder` the `done_order` setting (see
// checklistOrder). `setup` and `dark` are as for listResults.
//
// Items whose own text has every word of the query come first, then those
// that need their heading's words too. A query that isn't an item's whole
// text gets an Add row, last, so ↩ ticks the first match and ↑ ↩ adds, and
// with no match it's the only row, so ↩ adds. With no query, Untick all and
// Clear done go last (doneItemsResults).
//
// In the orders that keep items under their parents, an empty query shows
// the tree: each title indented once for each task row it's under, and the
// subtitle leaving out a parent that's one of those rows (see "Where done
// items go" in dev/docs/results.md).
function itemResults(list, setup, query, order = "", doneOrder = "last", dark = false) {
  const parents = checklistTaskParents(list.items);
  const ordered = checklistOrder(list.items, order, doneOrder, parents);
  const words = checklistWords(query);
  const tree = doneOrder !== "last" && !words.length;
  const own = [];
  const byHeading = [];
  for (const item of ordered.items) {
    const text = cleanInlineMarkdown(item.text);
    const heading = item.heading === null ? "" : cleanInlineMarkdown(item.heading);
    let depth = 0;
    for (let above = parents.get(item); above; above = parents.get(above)) depth++;
    const parentRow = tree && depth > 0 && parents.get(item).depth === item.depth - 1;
    const row = taskResult(
      list,
      item,
      tree ? "› ".repeat(depth) + text : text,
      [heading, item.parent === null || parentRow ? "" : cleanInlineMarkdown(item.parent)].filter(Boolean).join(" › "),
      setup,
      dark,
    );
    if (checklistMatches(text, words)) own.push(row);
    else if (checklistMatches(`${text}\n${heading}`, words)) byHeading.push(row);
  }
  const rows = own.concat(byHeading);
  const add = checklistAddText(list.items, query);
  if (add) rows.push(addItemResult(list, add));
  if (!query.trim()) {
    if (!list.items.length) rows.push(emptyChecklistResult(list));
    rows.push(...doneItemsResults(list));
  }
  return { items: rows, order: ordered.order };
}

// The `alltasks` results for every checklist in `lists` (most recently edited
// first, as for listResults), filtered by `query`, and the order to keep in
// the variable `order` for the next run: { items, order }. Open items come
// first, then done ones, each list's in document order, whatever the
// `done_order` setting, and as in itemResults, items whose own text matches
// the query come before those that need their heading or list's title too.
// With no query, Clear done goes last, as in `tasks`, clearing every list
// with done items to clear; there's no Add or Untick all row (see "All tasks"
// in dev/docs/results.md).
//
// The lists, and which items are done, are as they were when `alltasks`
// opened, so a tick, which makes its list the most recently edited, moves
// nothing. A list that wasn't there then goes first. `order` is "all:" and
// JSON: `lists`, the list IDs in order, and `done`, the done items' row
// `uid`s, as for checklistOrder. `setup` and `dark` are as for listResults.
function allTaskResults(lists, setup, query = "", order = "", dark = false) {
  const key = (list, item) => `${list.id}:${item.uid}`;
  const kept = order.startsWith("all:") ? JSON.parse(order.slice("all:".length)) : null;
  const wasDone = new Set(kept ? kept.done : lists.flatMap((list) => list.items.filter((item) => item.done).map((item) => key(list, item))));
  const rank = new Map(kept ? kept.lists.map((id, i) => [id, i]) : []);
  const ordered = lists.filter((list) => !rank.has(list.id)).concat(lists.filter((list) => rank.has(list.id)).sort((a, b) => rank.get(a.id) - rank.get(b.id)));
  const words = checklistWords(query);
  const open = [];
  const done = [];
  for (const list of ordered) {
    for (const item of list.items) {
      const text = cleanInlineMarkdown(item.text);
      const heading = item.heading === null ? "" : cleanInlineMarkdown(item.heading);
      const own = checklistMatches(text, words);
      if (!own && !checklistMatches(`${text}\n${heading}\n${list.title}`, words)) continue;
      const parent = item.parent === null ? "" : cleanInlineMarkdown(item.parent);
      const row = taskResult(list, item, text, [list.title, heading, parent].filter(Boolean).join(" › "), setup, dark);
      row.uid = key(list, item);
      (wasDone.has(row.uid) ? done : open).push({ row, own });
    }
  }
  const matches = open.concat(done);
  const rows = matches.filter((match) => match.own).concat(matches.filter((match) => !match.own)).map((match) => match.row);
  const icon = { path: greyIcon("no-lists", dark) };
  if (!lists.length) rows.push(noChecklistsResult(setup, dark));
  else if (!rows.length && words.length) rows.push({ title: `No tasks match "${query.trim()}"`, subtitle: "Each word is looked for in a task, its heading and its list's name", valid: false, icon });
  else if (!rows.length) rows.push({ title: "No tasks", subtitle: "Your checklists have no tasks", valid: false, icon });
  const clearing = ordered.filter((list) => checklistItemsToClear(list.items).length);
  const cleared = clearing.reduce((sum, list) => sum + checklistItemsToClear(list.items).length, 0);
  if (!words.length && cleared > 1) {
    const kept = lists.reduce((sum, list) => sum + list.items.filter((item) => item.done).length, 0) - cleared;
    const from = clearing.length === 1 ? clearing[0].title : `${clearing.length} checklists`;
    const subtitle = kept ? `From ${from}, keeping ${kept} with open tasks under ${kept === 1 ? "it" : "them"}` : `Deletes them from ${from}`;
    rows.push(clearDoneResult(cleared, subtitle, { lists: clearing.map((list) => list.id), clear: true }));
  }
  return { items: rows, order: `all:${JSON.stringify({ lists: ordered.map((list) => list.id), done: [...wasDone] })}` };
}

// A task's row: ↩ ticks or unticks it, ⌥↩ deletes it, with a subtitle
// saying what goes with it, and ⌘↩ sticks or opens its list, as on the
// list's row; ⌃ is turned off, as Alfred acts on it itself otherwise. Its
// `arg` names the list and the item for the actions, with `done` as shown,
// so ↩ pressed twice before the results rerun doesn't untick what it ticked.
// ⌘C and ⌘L take the task's text as the row shows it, and ⇧ previews its
// note.
function taskResult(list, item, title, subtitle, setup, dark) {
  const arg = JSON.stringify({ list: list.id, uid: item.uid, text: item.text, done: item.done });
  const text = cleanInlineMarkdown(item.text);
  return {
    uid: item.uid,
    title,
    subtitle,
    arg,
    quicklookurl: list.path,
    text: { copy: text, largetype: text },
    mods: { cmd: listOpenMod(list, setup), alt: { subtitle: deleteSubtitle(item), arg }, ctrl: { valid: false } },
    icon: { path: item.done ? "icons/done.png" : greyIcon("open", dark) },
  };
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
      mods: { cmd: { valid: false }, alt: { valid: false }, ctrl: { valid: false } },
      icon: { path: "icons/untick.png" },
    });
  }
  if (cleared > 1) {
    const kept = done - cleared;
    const subtitle = kept ? `Keeps ${kept} with open tasks under ${kept === 1 ? "it" : "them"}` : `Deletes them from ${list.title}`;
    rows.push(clearDoneResult(cleared, subtitle, { list: list.id, clear: true }));
  }
  return rows;
}

// The Clear done row, for `cleared` items, with `arg` for action.js.
function clearDoneResult(cleared, subtitle, arg) {
  return {
    title: `Clear ${cleared} completed tasks`,
    subtitle,
    arg: JSON.stringify(arg),
    mods: { cmd: { valid: false }, alt: { valid: false }, ctrl: { valid: false } },
    icon: { path: "icons/clear.png" },
  };
}

// The text the Add row adds for `query`, or "" when there's no Add row: the
// query is blank, or it's some item's whole text, ignoring case, accents and
// spacing, so "milk" can be added beside "Oat milk" but not twice. The action
// checks this again, so ↩ pressed twice before the results rerun adds the
// item once.
function checklistAddText(items, query) {
  const words = checklistWords(query);
  if (!words.length) return "";
  const wanted = words.join(" ");
  if (items.some((item) => checklistWords(cleanInlineMarkdown(item.text)).join(" ") === wanted)) return "";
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
    mods: { cmd: { valid: false }, alt: { valid: false }, ctrl: { valid: false } },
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
