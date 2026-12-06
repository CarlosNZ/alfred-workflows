#!/usr/bin/osascript -l JavaScript

// Marks a note as a checklist, or as not one:
//
//   mark.js "on <id>"    Mark as checklist
//   mark.js "off <id>"   Not a checklist
//
// The mark and the note ID come in one argument, as the `mark` External
// Trigger passes one string, with the ID last as it can contain spaces. Run by
// that trigger, for Scratch'n'Stick's actions menu, and by ⌥↩ on a list in
// `checklists`. See "Which notes are checklists" in dev/docs/results.md. Prints nothing
// (run returns undefined: an empty string prints a newline), so `checklists`,
// run again after ⌥↩, opens with an empty query; errors go to stderr, for
// Alfred's debugger.

ObjC.import("Foundation");

function run(argv) {
  loadLib(argv, "lib.js");
  loadLib(argv, "note-files.js");
  const arg = argv[0] || "";
  const space = arg.indexOf(" ");
  const mark = arg.slice(0, space);
  const id = arg.slice(space + 1);
  if (space < 0 || (mark !== "on" && mark !== "off") || !isNoteId(id)) {
    console.log(`Checklister: mark: expected "on <id>" or "off <id>", got ${JSON.stringify(arg)}`);
    return;
  }
  try {
    setChecklistMarks([id], mark === "on");
  } catch (error) {
    console.log(`Checklister: mark ${JSON.stringify(arg)}: ${error.message}`);
  }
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
