#!/usr/bin/osascript -l JavaScript

// ↩ on the lists' "Your earlier notes are still in the workflow's own folder"
// (the variable `show_old_notes`; see leftoverNotesItem in list.js): shows
// the default notes folder in Finder, so the user can move what's there to
// their notes folder, and records that it has, so the result isn't shown
// again (showLeftoverNotes in lib.js).

ObjC.import("Foundation");

function run(argv) {
  loadLib(argv, "lib.js");
  loadLib(argv, "text-rules.js");
  loadLib(argv, "note-files.js");
  loadLib(argv, "note-saving.js");
  showLeftoverNotes();
}

// Runs lib.js from this script's own folder, wherever the script is run from
// (JXA has no require). See "Loading lib.js" in DEVELOPMENT.md.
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
