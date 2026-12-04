#!/usr/bin/osascript -l JavaScript

// The lists' actions on sticky notes: argv[0] is the command, from the variable
// `sticky_action`, and argv[1] the note's ID, if any.
//
//   close <id>   ⌘↩ on a sticky note: closes its window
//   close        Close all sticky notes
//   show         Show all sticky notes
//   reopen       Reopen sticky notes
//   forget       ⌘↩ on Reopen sticky notes: leaves those notes closed
//   unstick <id> ⌘↩ on a closed sticky note: unsticks it
//
// See "The sticky notes list" and "Reopen sticky notes" in dev/docs/results.md.

ObjC.import("Foundation");

function run(argv) {
  loadLib(argv, "lib.js");
  loadLib(argv, "text-rules.js");
  loadLib(argv, "note-files.js");
  loadLib(argv, "note-saving.js");
  const [command, id = ""] = argv;
  if (id && !isNoteId(id)) throw new Error(`Not a note ID: ${JSON.stringify(id)}`);
  if (command === "close") return quitStickyNoteWindows(id ? { ids: [id] } : {});
  if (command === "show" && !id) return showStickyNoteWindows();
  if (command === "reopen" && !id) return reopenStickyNotes();
  if (command === "forget" && !id) return forgetReopenNotes();
  if (command === "unstick" && id) return unstickNote(noteStore(), id);
  throw new Error(`Unknown command: ${JSON.stringify(argv)}`);
}

function showStickyNoteWindows() {
  const ids = [...stickyNoteIds()];
  let listed = [];
  try {
    listed = noteStore().list({ ids }).map((note) => note.id);
  } catch (e) {
    // Without the notes folder the windows still come forward, in any order.
    console.log(e.message);
  }
  const order = ids.filter((id) => !listed.includes(id)).concat(listed.reverse());
  activateWindowProcesses(order.map((id) => stickyNotePid(id)).filter((pid) => pid !== null));
}

// How long reopenStickyNotes waits for each window to open.
const REOPEN_WAIT_SECONDS = 10;

// Runs the `stick` External Trigger once per note, as only an Alfred UI object
// can open a sticky window, one per run. Waiting for each window opens them in
// Show all's order, the most recently edited last, on top.
function reopenStickyNotes() {
  const notes = reopenNotes(noteStore()).reverse();
  for (const note of notes) {
    if (!runWorkflowTrigger("stick", note.id, workflowVariable, { wait: true })) continue;
    const deadline = Date.now() + REOPEN_WAIT_SECONDS * 1000;
    while (stickyNotePid(note.id) === null && Date.now() < deadline) delay(0.05);
  }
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
