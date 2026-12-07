#!/bin/zsh -f
# Checks parseChecklist, the results and the edits against the fixtures in
# dev/fixtures/:
#
#   <name>.md             a note
#   <name>.model.json     its items (parseChecklist), one per line
#   <name>.queries.json   optional: cases for the note's `tasks` results, each
#                         a query when `tasks` opens, or an object that opens
#                         it with no query, then changes the note (`tick`: the
#                         first item with this text; `add`: an item with this
#                         text; `clear` or `untick`: Clear done or Untick all)
#                         and runs again with `query` and the order kept;
#                         `done_order` sets the setting for both runs
#   <name>.results.json   the results expected for each case
#   <name>.edits.json     optional: edits to the note, each `tick` or `delete`
#                         (the first item with this text, ticked or unticked,
#                         or deleted), `add` (an item with this text), or
#                         `clear` or `untick` (Clear done or Untick all)
#   <name>.edited.json    the note's lines after each edit, and the lines a
#                         delete removed, which put back must give the note
#   lists.results.json    the `checklists` results expected, the fixture notes
#                         being the lists, in order by name
#   sns-update.results.json  which Scratch'n'Stick versions are older than
#                         1.1.0 (isOlderVersion), and the `checklists` results
#                         with the update row, for the first list and for none
#   no-sns.results.json   without Scratch'n'Stick sticking the lists: the
#                         first list's `checklists` result with it missing or
#                         disabled and with another notes folder, the
#                         `checklists` result with no lists in Checklister's
#                         own folder, and the `alltasks` results for "pack"
#
# Except in no-sns, Scratch'n'Stick can stick the lists. Each list's path is
# /notes/<name>.md, so the results don't depend on where the fixtures are.
#   add.results.json      the "Add to Checklist" results expected, the
#                         fixture notes being the lists, in order by name,
#                         the first with an icon from Scratch'n'Stick: for a
#                         text over two lines, for "passport", an item in
#                         some lists, and for no lists
#   all.results.json      the `alltasks` results expected, the fixture notes
#                         being the lists, in order by name: when it opens,
#                         after ticking "Book flights" in travel.md, which
#                         makes travel the most recently edited, with the
#                         order kept, and for two queries
#
# With -u, writes the .model.json, .results.json and .edited.json files as they
# are instead, so a change shows in git diff.

emulate -L zsh
here=${0:A:h}
workflow=${here:h}
fixtures=$here/fixtures
update=0
[[ ${1-} == -u ]] && update=1
out=$(mktemp -d)
trap "rm -rf ${(q)out}" EXIT

osascript -l JavaScript -e '
  ObjC.import("Foundation");
  const read = (path) => $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null).js;
  const write = (path, text) => $(text).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null);
  const exists = (path) => $.NSFileManager.defaultManager.fileExistsAtPath(path);
  const lines = (values) => (values.length ? `[\n${values.join(",\n")}\n]\n` : "[]\n");
  const caseJson = (label, rows, order) =>
    `{"case": ${JSON.stringify(label)},${order === undefined ? "" : ` "order": ${JSON.stringify(order)},`} "items": [\n` +
    rows.map((row) => JSON.stringify(row)).join(",\n") + "\n]}";

  const SNS = { cantStick: "", openWith: null, defaultFolder: false };

  function run(argv) {
    const [workflow, out, fixtures, ...notes] = argv;
    for (const file of [
      "vendor/markdown-it/markdown-it.umd.min.js",
      "scripts/lib.js",
      "scripts/note-files.js",
      "scripts/text-rules.js",
      "scripts/note-tasks.js",
      "scripts/model.js",
      "scripts/results.js",
      "scripts/edits.js",
    ])
      (0, eval)(read(`${workflow}/${file}`));
    const md = noteTaskParser(markdownit);
    const lists = [];
    for (const note of notes) {
      const name = note.split("/").pop().replace(/\.md$/, "");
      const text = read(note);
      const items = parseChecklist(text, md);
      const itemNamed = (itemText) => {
        const item = items.find((i) => i.text === itemText);
        if (!item) throw new Error(`${name}: no item "${itemText}"`);
        return item;
      };
      write(`${out}/${name}.model.json`, lines(items.map((item) => JSON.stringify(item))));
      const path = `/notes/${name}.md`;
      const list = { id: name, title: noteSummary(text).title, path, text, items };
      lists.push(list);
      const queries = `${fixtures}/${name}.queries.json`;
      if (exists(queries)) {
        const cases = JSON.parse(read(queries)).map((c) => {
          if (typeof c === "string") {
            const { items: rows, order } = itemResults(list, SNS, c, "");
            return caseJson(c, rows, order);
          }
          const first = itemResults(list, SNS, "", "", c.done_order);
          let changed = text;
          if (c.tick !== undefined) {
            const item = itemNamed(c.tick);
            changed = tickChecklistItem(changed, item, !item.done);
          }
          if (c.add !== undefined) changed = addChecklistItem(changed, parseChecklist(changed, md), c.add);
          if (c.clear) changed = clearDoneChecklistItems(changed, parseChecklist(changed, md));
          if (c.untick) changed = untickAllChecklistItems(changed, parseChecklist(changed, md));
          const again = { id: name, title: noteSummary(changed).title, path, text: changed, items: parseChecklist(changed, md) };
          const { items: rows, order } = itemResults(again, SNS, c.query || "", first.order, c.done_order);
          return caseJson(c, rows, order);
        });
        write(`${out}/${name}.results.json`, lines(cases));
      }
      const edits = `${fixtures}/${name}.edits.json`;
      if (exists(edits)) {
        const cases = JSON.parse(read(edits)).map((c) => {
          let changed;
          let removed;
          if (c.tick !== undefined) {
            const item = itemNamed(c.tick);
            changed = tickChecklistItem(text, item, !item.done);
          } else if (c.delete !== undefined) {
            ({ text: changed, removed } = deleteChecklistItem(text, itemNamed(c.delete)));
            const back = changed.split("\n");
            back.splice(removed.at, 0, ...removed.lines);
            if (back.join("\n") !== text) throw new Error(`${name}: putting back what ${JSON.stringify(c)} removed gives other text`);
          } else if (c.clear) {
            changed = clearDoneChecklistItems(text, items);
          } else if (c.untick) {
            changed = untickAllChecklistItems(text, items);
          } else {
            changed = addChecklistItem(text, items, c.add);
          }
          return (
            `{"case": ${JSON.stringify(c)},${removed ? ` "removed": ${JSON.stringify(removed)},` : ""} "lines": ` +
            (changed === null ? "null}" : `[\n${changed.split("\n").map((line) => JSON.stringify(line)).join(",\n")}\n]}`)
          );
        });
        write(`${out}/${name}.edited.json`, lines(cases));
      }

    }
    const summaries = lists.map((list) => ({
      id: list.id,
      title: list.title,
      path: list.path,
      text: list.text,
      total: list.items.length,
      done: list.items.filter((item) => item.done).length,
    }));
    write(`${out}/lists.results.json`, lines(listResults(summaries, SNS).map((row) => JSON.stringify(row))));
    const noSns = { cantStick: "no-sns", openWith: "TextEdit", defaultFolder: false };
    write(
      `${out}/no-sns.results.json`,
      lines([
        ...listResults(summaries.slice(0, 1), noSns),
        ...listResults(summaries.slice(0, 1), { cantStick: "other-folder", openWith: null, defaultFolder: false }),
        ...listResults([], { cantStick: "no-sns", openWith: null, defaultFolder: true }),
        ...allTaskResults(lists, noSns, "pack").items,
      ].map((row) => JSON.stringify(row))),
    );
    const withIcons = lists.map((list, i) => ({ ...list, icon: i ? null : "/sns/badge.svg" }));
    write(
      `${out}/add.results.json`,
      lines([
        caseJson("  Call the plumber\nabout the tap ", addToListResults(withIcons, "  Call the plumber\nabout the tap ", SNS)),
        caseJson("passport", addToListResults(withIcons, "passport", SNS)),
        caseJson("no lists", addToListResults([], "milk", SNS)),
      ]),
    );
    const opened = allTaskResults(lists, SNS);
    const travel = lists.find((list) => list.id === "travel");
    const ticked = tickChecklistItem(read(`${fixtures}/travel.md`), travel.items.find((item) => item.text === "Book flights"), true);
    const again = allTaskResults(
      [{ ...travel, text: ticked, items: parseChecklist(ticked, md) }, ...lists.filter((list) => list !== travel)],
      SNS,
      "",
      opened.order,
    );
    write(
      `${out}/all.results.json`,
      lines([
        caseJson("", opened.items, opened.order),
        caseJson({ tick: "Book flights" }, again.items, again.order),
        ...["pack", "no such task"].map((query) => caseJson(query, allTaskResults(lists, SNS, query).items)),
      ]),
    );
    const versions = ["1.0.1", "1.1", "1.1.0", "1.1.0-beta.1", "1.0.9-beta.1", "1.2.0", "1.10.0", "2.0"];
    const update = { version: "1.0.1", icon: "/sns/icon.png" };
    write(
      `${out}/sns-update.results.json`,
      lines([
        ...versions.map((v) => JSON.stringify({ version: v, older: isOlderVersion(v, "1.1.0") })),
        ...listResults(summaries.slice(0, 1), SNS, update).map((row) => JSON.stringify(row)),
        ...listResults([], SNS, update).map((row) => JSON.stringify(row)),
      ]),
    );
  }' $workflow $out $fixtures $fixtures/*.md || exit 1

failures=0
for got in $out/*.json; do
  expected=$fixtures/${got:t}
  if (( update )); then
    cmp -s $got $expected || { cp $got $expected; print -r -- "wrote ${expected:t}" }
  elif cmp -s $got $expected; then
    print -r -- "ok    ${got:t:r}"
  else
    print -r -- "FAIL  ${got:t:r}"
    diff -u --label expected --label got $expected $got 2>&1 | sed 's/^/      /'
    (( failures++ ))
  fi
done

(( update )) && exit 0
print
if (( failures )); then print "FAILED: $failures"; exit 1; else print "All passed"; fi
