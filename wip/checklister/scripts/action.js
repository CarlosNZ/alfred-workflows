#!/usr/bin/osascript -l JavaScript

// Run Script for the actions on `tasks` results, whose `arg` names the list
// and the item (see itemResults in results.js):
//
//   action.js enter <arg>    ↩: ticks or unticks the item, adds one from
//                            the Add row, or unticks all or clears done
//                            items from those rows, in each of `lists`
//                            for the Clear done row of `alltasks`
//   action.js delete <arg>   ⌥↩: deletes the item
//
// It finds the item again by its uid in the note as it is now, and does
// nothing if it has gone, its text has changed, or it's no longer as the
// results showed it, so a key pressed again before the results rerun does
// nothing. Untick all and Clear done work on the items done when they run, so
// pressed again they find none. Alfred stays open (vitoclose), so errors go to stderr, for Alfred's
// debugger, rather than a notification.
//
// It prints Alfred's output with the variable `added`, "1" after an add and
// empty otherwise, which sends `tasks` round again with an empty query (see
// "Keeping Alfred open after ↩" in dev/docs/rerun.md).

ObjC.import("Foundation");

function run(argv) {
  for (const file of ["lib.js", "note-files.js", "text-rules.js", "note-tasks.js", "note-saving.js", "model.js", "results.js", "edits.js"]) {
    loadLib(argv, file);
  }
  loadLib(argv, "../vendor/markdown-it/markdown-it.umd.min.js");
  const [verb, json] = argv;
  let added = false;
  try {
    const arg = JSON.parse(json);
    const md = noteTaskParser(markdownit);
    const folder = checklistNotesFolder();
    let saved = false;
    for (const id of arg.lists || [arg.list]) saved = changeChecklistNote(folder, id, (text) => changedText(verb, arg, text, md)) || saved;
    added = saved && verb === "enter" && arg.add !== undefined;
  } catch (error) {
    console.log(`Checklister: ${verb} ${json}: ${error.message}`);
  }
  return JSON.stringify({ alfredworkflow: { arg: "", variables: { added: added ? "1" : "" } } });
}

// The note's new text for the action, or null to leave it as it is.
function changedText(verb, arg, text, md) {
  const items = parseChecklist(text, md);
  if (verb === "enter" && arg.add !== undefined) {
    return checklistAddText(items, arg.add) ? addChecklistItem(text, items, arg.add) : null;
  }
  if (verb === "enter" && arg.untick) return untickAllChecklistItems(text, items);
  if (verb === "enter" && arg.clear) return clearDoneChecklistItems(text, items);
  const item = items.find((i) => i.uid === arg.uid && i.text === arg.text);
  if (!item) return null;
  if (verb === "enter") return tickChecklistItem(text, item, !arg.done);
  if (verb === "delete") return deleteChecklistItem(text, item).text;
  throw new Error(`Unknown action: ${verb}`);
}

// Runs a script from this script's own folder, wherever it's run from (JXA
// has no require). See "Loading lib.js" in Scratch'n'Stick's DEVELOPMENT.md.
function loadLib(argv, relativePath) {
  const args = ObjC.deepUnwrap($.NSProcessInfo.processInfo.arguments);
  let script = args[args.length - argv.length - 1];
  if (!script.startsWith("/")) script = `${$.NSFileManager.defaultManager.currentDirectoryPath.js}/${script}`;
  const path = $(script).stringByDeletingLastPathComponent.stringByAppendingPathComponent(relativePath).stringByStandardizingPath.js;
  const source = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null);
  if (source.isNil()) throw new Error(`Can't load ${path}`);
  (0, eval)(source.js);
  return path;
}
