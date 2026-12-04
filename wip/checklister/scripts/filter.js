#!/usr/bin/osascript -l JavaScript

// Script Filter for both keywords:
//
//   filter.js lists <query>   the checklists, most recently edited first
//   filter.js tasks <query>   the tasks of the list in the variable `list`
//                             (from `checklists`), or of the most recently
//                             edited checklist
//
// `tasks` returns `list` and `order` as its own variables, which Alfred gives
// back on each run while its results are showing (see "What Alfred does on a
// rerun" in DESIGN.md), and reruns, so a change from action.js shows.

ObjC.import("Foundation");

function run(argv) {
  for (const file of ["lib.js", "note-files.js", "text-rules.js", "note-tasks.js", "model.js", "results.js"]) {
    loadLib(argv, file);
  }
  loadLib(argv, "../vendor/markdown-it/markdown-it.umd.min.js");
  const [mode, query = ""] = argv;
  let output;
  try {
    const folder = checklistNotesFolder();
    output = mode === "tasks" ? tasksOutput(folder, query) : listsOutput(folder, query);
  } catch (error) {
    output = { items: [errorResult(error)] };
  }
  return JSON.stringify(output);
}

function listsOutput(folder, query) {
  const lists = checklistsIn(folder).map((list) => ({
    id: list.id,
    title: list.title,
    total: list.items.length,
    done: list.items.filter((item) => item.done).length,
  }));
  return { skipknowledge: true, items: listResults(lists, query) };
}

function tasksOutput(folder, query) {
  const id = workflowVariable("list");
  const list = id ? readChecklist(folder, id, noteTaskParser(markdownit)) : checklistsIn(folder)[0] || null;
  if (!list) {
    const gone = {
      title: "This checklist has gone",
      subtitle: `Type "${workflowVariable("keyword_lists")}" to choose another`,
      valid: false,
    };
    return { variables: { list: id }, items: [id ? gone : noChecklistsResult()] };
  }
  const { items, order } = itemResults(list, query, workflowVariable("order"));
  // Reruns so an action shows. TO-DO: step 4 of DESIGN.md's build plan makes
  // a run with nothing changed cheap, and this 0.2.
  return { rerun: 1, skipknowledge: true, variables: { list: list.id, order }, items };
}

// The checklists in the notes folder, most recently edited first, recording
// any new ones in state.json.
function checklistsIn(folder) {
  const state = readChecklistState();
  const { lists, marked } = readChecklists(folder, state, noteTaskParser(markdownit));
  if (marked) writeChecklistState(state);
  return lists;
}

function errorResult(error) {
  if (error.missingFolder) return { title: "Missing notes folder", subtitle: error.missingFolder, valid: false };
  return { title: "Checklister can't read your notes", subtitle: error.message, valid: false };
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
