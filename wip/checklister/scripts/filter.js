#!/usr/bin/osascript -l JavaScript

// Results for the keywords, run by filter.sh when its cached output can't be
// used:
//
//   filter.js lists           the checklists, most recently edited first,
//                             which Alfred filters by the query
//   filter.js tasks <query>   the tasks of the list in the variable `list`
//                             (from `checklists`), or of the most recently
//                             edited checklist
//   filter.js all <query>     the tasks of every checklist
//   filter.js add             the checklists to add the "Add to Checklist"
//                             Universal Action's text to, in the variable
//                             `add_text`, which Alfred filters by the query
//
// Prints two lines: the paths the results depend on, tab-separated, the notes
// folder first (none when there's an error), for filter.sh's cache (see "The
// rerun cache" in dev/docs/rerun.md); then the Script Filter JSON.
//
// `tasks` returns `list` and `order` as its own variables, and `all` returns
// `order`, which Alfred gives back on each run while its results are showing
// (see "Keeping the list and the order" in dev/docs/rerun.md). Both rerun, so
// a change from action.js shows.

ObjC.import("Foundation");

function run(argv) {
  for (const file of ["lib.js", "note-files.js", "text-rules.js", "note-tasks.js", "model.js", "results.js", "edits.js"]) {
    loadLib(argv, file);
  }
  loadLib(argv, "../vendor/markdown-it/markdown-it.umd.min.js");
  const [mode, query = ""] = argv;
  let paths = [];
  let output;
  try {
    const folder = checklistNotesFolder();
    paths = [folder, ...checklistInputPaths(folder)];
    if (mode === "tasks") output = tasksOutput(folder, query);
    else if (mode === "all") output = allTasksOutput(folder, query, paths);
    else if (mode === "add") output = addOutput(folder, paths);
    else output = listsOutput(folder);
  } catch (error) {
    paths = [];
    output = { items: [errorResult(error)] };
  }
  return `${paths.join("\t")}\n${JSON.stringify(output)}`;
}

function listsOutput(folder) {
  const dark = alfredThemeIsDark();
  const iconFor = snsListIcons(folder, dark);
  const lists = checklistsIn(folder).map((list) => ({
    id: list.id,
    title: list.title,
    path: list.path,
    text: list.text,
    total: list.items.length,
    done: list.items.filter((item) => item.done).length,
    icon: iconFor(list.id),
  }));
  return { skipknowledge: true, items: listResults(lists, resultsSetup(folder, lists), snsUpdateNeeded(), dark) };
}

function tasksOutput(folder, query) {
  const id = workflowVariable("list");
  const list = id ? readChecklist(folder, id, noteTaskParser(markdownit)) : checklistsIn(folder)[0] || null;
  if (!list) {
    const gone = {
      title: "This checklist has gone",
      subtitle: `Type "${workflowVariable("keyword_lists")}" to choose another`,
      valid: false,
      icon: ERROR_ICON,
    };
    return { variables: { list: id }, items: [id ? gone : noChecklistsResult(resultsSetup(folder, []), alfredThemeIsDark())] };
  }
  const setup = resultsSetup(folder, [list]);
  const { items, order } = itemResults(list, setup, query, workflowVariable("order"), workflowVariable("done_order") || "last", alfredThemeIsDark());
  return { rerun: 0.2, skipknowledge: true, variables: { list: list.id, order }, items };
}

function allTasksOutput(folder, query, paths) {
  const lists = checklistsWithoutText(folder, paths);
  const { items, order } = allTaskResults(lists, resultsSetup(folder, lists), query, workflowVariable("order"), alfredThemeIsDark());
  return { rerun: 0.2, skipknowledge: true, variables: { order }, items };
}

function addOutput(folder, paths) {
  const dark = alfredThemeIsDark();
  const iconFor = snsListIcons(folder, dark);
  const lists = checklistsWithoutText(folder, paths).map((list) => ({ ...list, icon: iconFor(list.id) }));
  return { skipknowledge: true, items: addToListResults(lists, workflowVariable("add_text"), resultsSetup(folder, lists), dark) };
}

// checklistsIn, through the checklists cache, which leaves out the notes'
// text, as neither `alltasks` nor the Universal Action's rows show it.
function checklistsWithoutText(folder, paths) {
  return cachedChecklists(paths, () => checklistsIn(folder).map(({ text, ...list }) => list));
}

// What the results need to know about the notes folder and Scratch'n'Stick
// (see listResults in results.js). The default app is looked up for the
// first of `lists` alone, as every note is a .md file.
function resultsSetup(folder, lists) {
  const cantStick = cantStickReason(folder);
  return {
    cantStick,
    openWith: cantStick && lists.length ? defaultAppName(lists[0].path) : null,
    defaultFolder: isDefaultNotesFolder(folder),
  };
}

// The checklists in the notes folder, most recently edited first, marking any
// new ones in state.json.
function checklistsIn(folder) {
  const { lists, unmarked } = readChecklists(folder, readChecklistState(), noteTaskParser(markdownit));
  if (unmarked.length) setChecklistMarks(unmarked, true, { onlyUnmarked: true });
  return lists;
}

const ERROR_ICON = { path: "icons/error.png" };

function errorResult(error) {
  if (error.missingFolder) return { title: "Missing notes folder", subtitle: error.missingFolder, valid: false, icon: ERROR_ICON };
  return { title: "Checklister can't read your notes", subtitle: error.message, valid: false, icon: ERROR_ICON };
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
