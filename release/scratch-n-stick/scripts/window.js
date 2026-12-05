#!/usr/bin/osascript -l JavaScript

// The note window's actions, run by its Alfred UI events (see ui/). <form> is
// "quick" or "sticky", the bundle the window opened from; <text> is the
// editor's text ({value:editor.text}), escaped as in the window.
//
//   launched <id> <form> <mode>   the window opened: records its state
//   save <id> <form> <text>       typing stopped: saves the text
//   toggle <id> <form> <text>     the Edit / Preview button or menu item
//   edit <id> <form> <text>       ↩ in Preview: to Edit
//   view <id> <form> <text>       ⌘↩ in Edit: saves, to Preview
//   colour <id> <form> <slot>     the colour picker, or ⌘1 to ⌘6
//   icon <id> <form> <icon>       the icon picker: an icon, or "none"
//   fontsize <id> <form> <size>   the Font size menu, or "bigger" (⌘+),
//                                 "smaller" (⌘−), "default" (⌘0)
//   collapse <id> <form> <text>   a double-click on a sticky window's top strip
//   menu <id> <form> <text>       the … button or ⌘K: the actions menu
//   trash <id> <form> <text>      Move to Trash
//   share <id> <form> <text>      Share…
//   copyrich <id> <form> <text>   Copy as Rich Text
//   copytext <id> <form> <text>   Copy as Markdown Text
//   checklist <id> <form> <on|off>
//                                 Mark as Checklist or Not a Checklist, which
//                                 Checklister's `mark` trigger records
//   stick <id> <form> <text>      Stick or ⌘D in a quick view
//   unstick <id> <form> <text>    Close and Unstick in a sticky window
//   tick <id> <form> <line> <x|o>  a task box in Preview (from changed.sh)
//   resolve <id> <form> <choice> <text>
//                                 a button in the bar a save showed when the
//                                 note changed elsewhere: "replace", "keep" or
//                                 "discard"
//   refresh <id> <form>           the note's file changed (from pulse.sh)
//   quit <id> <form> <text>       the window closed
//
// The pickers open and close through scripts/picker.sh, not here.
//
// Nothing is saved from Preview, where the hidden editor holds stale text, so
// the mode comes from the window's state. Saves check that the note hasn't
// changed elsewhere since the window last loaded or saved it, and ask what to
// do if it has (see "Changes made elsewhere" in dev/docs/windows.md). Every
// action but launched, save, stick and quit does nothing when the window has
// no state of its form (its `launched` failed, or it handed over to a sticky
// window), as its mode is unknown. In a quick view these run inside Alfred's
// process, so nothing here may wait on Alfred. See dev/docs/windows.md and
// dev/docs/window-ui.md.

ObjC.import("Foundation");
ObjC.import("unistd");

function run(argv) {
  const workflowFolder = $(loadLib(argv, "lib.js")).stringByDeletingLastPathComponent.stringByDeletingLastPathComponent.js;
  loadLib(argv, "text-rules.js");
  loadLib(argv, "note-files.js");
  loadLib(argv, "note-saving.js");
  loadLib(argv, "note-tasks.js");
  const [command, escapedId, form, ...rest] = argv;
  const id = unescapeFromAlfredUi(escapedId || "");
  if (form !== "quick" && form !== "sticky") throw new Error(`Unknown form: ${form}`);
  const context = readNoteContext(id, form);
  if (!context) throw new Error(`No window context for ${JSON.stringify(id)}`);
  const store = noteStore(context.folder);
  switch (command) {
    case "launched":
      return launched(store, workflowFolder, context, id, form, rest[0]);
    case "save":
      return save(store, workflowFolder, context, id, form, unescapeFromAlfredUi(rest[0] || ""));
    case "toggle":
    case "edit":
    case "view":
      return switchMode(store, workflowFolder, context, id, form, unescapeFromAlfredUi(rest[0] || ""), command === "toggle" ? null : command);
    case "quit":
      quit(store, context, id, form, unescapeFromAlfredUi(rest[0] || ""));
      return;
    case "stick":
      return stick(store, workflowFolder, context, id, form, unescapeFromAlfredUi(rest[0] || ""));
    case "unstick":
      return closeAndUnstick(id, form);
    case "colour":
      return setColour(store, workflowFolder, context, id, form, rest[0]);
    case "icon":
      return setIcon(store, workflowFolder, context, id, form, rest[0]);
    case "fontsize":
      return setFontSize(store, workflowFolder, context, id, form, rest[0]);
    case "collapse":
      return toggleCollapsed(store, workflowFolder, context, id, form, unescapeFromAlfredUi(rest[0] || ""));
    case "menu":
      return actionsMenu(store, workflowFolder, id, form, unescapeFromAlfredUi(rest[0] || ""));
    case "trash":
      return trashNote(store, workflowFolder, context, id, form, unescapeFromAlfredUi(rest[0] || ""));
    case "share":
    case "copyrich":
    case "copytext":
      return shareNote(store, workflowFolder, context, id, form, command, unescapeFromAlfredUi(rest[0] || ""));
    case "checklist":
      return markChecklist(id, form, rest[0]);
    case "tick":
      return tick(store, context, id, form, Number(rest[0]), rest[1]);
    case "resolve":
      return resolve(store, workflowFolder, id, form, rest[0], unescapeFromAlfredUi(rest[1] || ""));
    case "refresh":
      return refresh(store, workflowFolder, context, id, form);
    default:
      throw new Error(`Unknown command: ${command}`);
  }
}

// The window has opened: records its state, and a sticky window marks its note
// sticky (once saved). A quick view of a note that's sticky hands over to the
// stick route instead, and one whose note changed since list.js wrote its
// bundle shows the note as it is now (see "Seamless quick views" in
// dev/docs/windows.md). A sticky window's saved size is corrected for
// collapsing (see "Collapsing" in dev/docs/window-ui.md).
function launched(store, workflowFolder, context, id, form, mode) {
  if (form === "quick" && stickyNotePid(id) !== null) {
    return JSON.stringify({ finish: { variables: { stick_note: escapeForAlfredUi(id) } } });
  }
  const pid = $.getppid();
  const collapsed = form === "sticky" && context.collapsed != null;
  const launched = form === "sticky" ? processLaunchTime(pid) : null;
  writeNoteState(id, { form, pid, ...(launched === null ? {} : { launched }), mode, collapsed });
  if (form === "sticky" && store.exists(id)) store.updateMeta(id, { sticky: true });
  closeNotePickerState(id);
  if (form === "sticky") return stickyWindowSize(pid, collapsed);
  const note = form === "quick" ? store.read(id) : null;
  if (!note || textHash(note.text) === context.textHash) return;
  if (mode === "edit") {
    updateNoteContext(id, form, { textHash: textHash(note.text) });
    return JSON.stringify({ update: { ids: { editor: { text: escapeForAlfredUi(note.text) } } } });
  }
  return JSON.stringify({ update: { ids: { web: { src: writeNotePage(id, form, note.text) } } } });
}

// Typing has stopped: saves the editor's text, if it's the editor's, or asks
// what to do if the note changed elsewhere. The event fires about a second
// late, so it can come after a switch to Preview.
function save(store, workflowFolder, context, id, form, text) {
  const state = windowState(id);
  if (!isEditorText(state, form, text)) return;
  return conflictPrompt(workflowFolder, context, id, form, state, saveEditorText(store, context, id, form, text));
}

// Saves the editor's text, unless the note changed or went elsewhere since
// the window last loaded or saved it (its context's textHash), and records
// it. Returns store.save's result.
function saveEditorText(store, context, id, form, text) {
  const base = "textHash" in context ? { base: context.textHash } : {};
  const result = store.save(id, text, base);
  if (result !== "conflict" && result !== "gone") recordNoteWindowText(store, id, form, text);
  return result;
}

// Whether a save's result says the note changed ("conflict") or went ("gone")
// elsewhere, so it wasn't saved.
function isConflict(result) {
  return result === "conflict" || result === "gone";
}

// Asks what to do in a bar, if a save's `result` says the note changed or
// went elsewhere (isConflict), and records that in the window's state, so the
// pulse leaves the window alone until it's answered; otherwise undefined. The
// bar stays up while the user types on, and their saves meanwhile find the
// same change, so it's shown once for each.
function conflictPrompt(workflowFolder, context, id, form, state, result) {
  const kind = { conflict: "changed", gone: "gone" }[result];
  if (!kind) return undefined;
  if (state && state.conflict === kind) return undefined;
  if (state) writeNoteState(id, Object.assign(state, { conflict: kind }));
  return JSON.stringify(noteConflictPrompt({ workflowFolder, context, id, form, kind }));
}

// A button in the bar: "replace" puts the file's text in the editor,
// "keep" saves the editor's text over it (or as it, if the note went), and
// "discard" closes the window without saving. A note gone by the time of
// "replace" has nothing to replace with, so the window closes then too.
function resolve(store, workflowFolder, id, form, choice, text) {
  const state = windowState(id);
  const close = noteConflictPromptClose({ workflowFolder, form });
  if (!state || state.form !== form) return JSON.stringify(close);
  delete state.conflict;
  const note = choice === "replace" ? store.read(id) : null;
  if (choice === "discard" || (choice === "replace" && !note)) {
    writeNoteState(id, Object.assign(state, { gone: true }));
    return JSON.stringify(Object.assign(close, noteCloseAction(form).src));
  }
  if (choice === "keep") {
    store.save(id, text);
    recordNoteWindowText(store, id, form, text);
    writeNoteState(id, state);
    return JSON.stringify(close);
  }
  if (choice !== "replace") throw new Error(`Unknown choice: ${choice}`);
  recordNoteWindowText(store, id, form, note.text);
  writeNoteState(id, state);
  const update = close.update || (close.update = { ids: {} });
  update.ids.editor = Object.assign(update.ids.editor || {}, { text: escapeForAlfredUi(note.text) });
  return JSON.stringify(close);
}

// The pulse found the note's file changed: shows it as it is now, or closes
// the window if it's gone. In Edit, only once the user has pressed no key and
// clicked nothing for a moment, so the editor's text has been saved; until
// then the pulse tries again, and a save meanwhile asks what to do. See
// "Changes made elsewhere" in dev/docs/windows.md.
function refresh(store, workflowFolder, context, id, form) {
  const state = windowState(id);
  if (!state || state.form !== form || state.conflict || state.gone) return;
  const mode = state.mode === "view" ? "view" : "edit";
  if (mode === "edit" && !noteUserIsQuiet()) return;
  const note = store.read(id);
  if (!note && context.textHash === null) {
    recordNoteWindowFile(store, id, form);
    return;
  }
  if (!note) {
    writeNoteState(id, Object.assign(state, { gone: true }));
    return JSON.stringify(noteCloseAction(form).src);
  }
  if (textHash(note.text) === context.textHash) {
    recordNoteWindowFile(store, id, form);
    return;
  }
  const ids = mode === "edit" ? { editor: { text: escapeForAlfredUi(note.text) } } : { web: { src: writeNotePage(id, form, note.text) } };
  recordNoteWindowText(store, id, form, note.text);
  const actions = { update: { ids } };
  if (state.collapsed) {
    const options = noteWindowOptions(context, { workflowFolder, id, form, mode });
    options.text = note.text;
    actions.replace = { ids: { collapsedtitle: noteWindowPart(options, "collapsedtitle") } };
  }
  return JSON.stringify(actions);
}

// Switches to mode `to` ("edit" or "view"), or to the other mode when `to` is
// null, through the saved file, and records the mode in the sidecar (see
// "Switching mode" in dev/docs/view-mode.md). Does nothing when the window is
// already in mode `to`: ⌘↩ is a shortcut of the whole window, so it arrives in
// Preview too.
function switchMode(store, workflowFolder, context, id, form, text, to) {
  const state = windowState(id);
  if (!state || state.form !== form || state.collapsed) return;
  const from = state.mode === "view" ? "view" : "edit";
  if (to === from) return;
  if (from === "edit") {
    const saved = saveEditorText(store, context, id, form, text);
    if (isConflict(saved)) return conflictPrompt(workflowFolder, context, id, form, state, saved);
  }
  const mode = from === "edit" ? "view" : "edit";
  const note = store.read(id);
  const current = note ? note.text : "";
  const options = noteWindowOptions(context, { workflowFolder, id, form, mode });
  const { image, tooltip, accessibility } = findNoteComponent(noteWindowPart(options, "actions"), "toggle");
  const ids = { toggle: { image, tooltip, accessibility } };
  // A quick view's key hints are replaced rather than updated, so they're
  // laid out for their new text: Alfred UI doesn't measure a label again
  // when an update changes it.
  const replace = form === "quick" ? { ids: { keyhints: noteWindowPart(options, "keyhints") } } : undefined;
  if (closeNotePickerState(id)) Object.assign(ids, noteDropdownsClosed());
  if (mode === "edit") {
    Object.assign(ids, { web: { opacity: 0 }, editor: { hidden: false, text: escapeForAlfredUi(current), focus: true } });
    // A quick view's strip along the top has the page's colour in View (see
    // scripts/changed.sh), and Alfred's own background in Edit.
    if (form === "quick") ids.titlestrip = { opacity: 0 };
  } else {
    Object.assign(ids, { editor: { hidden: true }, web: { src: writeNotePage(id, form, current) } });
  }
  recordNoteWindowText(store, id, form, current);
  writeNoteState(id, Object.assign(state, { mode }));
  store.updateMeta(id, { mode });
  return JSON.stringify({ replace, update: { ids } });
}

// Gives the note the colour in slot `slot` (1 to 6) of the window's palette, in
// its sidecar and context, and rebuilds the customise group and the colour
// picker, hidden. The action that ran this has already changed a sticky
// window's tint, but in Preview the page covers it, so the page is reloaded.
function setColour(store, workflowFolder, context, id, form, slot) {
  const colour = notePaletteColour(context.palette || noteDefaultPalette(), slot);
  if (!colour) throw new Error(`Unknown colour: ${slot}`);
  const state = windowState(id);
  if (!state || state.form !== form) return;
  store.updateMeta(id, { colour: colour.slot });
  updateNoteContext(id, form, { colour: colour.slot });
  const mode = state.mode === "view" ? "view" : "edit";
  const options = noteWindowOptions(Object.assign(context, { colour: colour.slot }), { workflowFolder, id, form, mode });
  const customise = noteWindowPart(options, "customise");
  const colourpicker = findNoteComponent(noteWindowPart(options, "content"), "colourpicker");
  closeNotePickerState(id);
  const ids = noteDropdownsClosed();
  delete ids.colourpicker;
  if (form === "sticky" && mode === "view") {
    const note = store.read(id);
    ids.web = { src: writeNotePage(id, form, note ? note.text : "") };
  }
  return JSON.stringify({ replace: { ids: { customise, colourpicker } }, update: { ids } });
}

// Gives the note the icon `name`, or none for "none", in its sidecar and
// context, and rebuilds the customise group and the icon picker, hidden.
function setIcon(store, workflowFolder, context, id, form, name) {
  if (name !== "none" && !noteIconByName(name)) throw new Error(`Unknown icon: ${name}`);
  const state = windowState(id);
  if (!state || state.form !== form) return;
  const icon = name === "none" ? null : name;
  store.updateMeta(id, { icon });
  updateNoteContext(id, form, { icon });
  const mode = state.mode === "view" ? "view" : "edit";
  const options = noteWindowOptions(Object.assign(context, { icon }), { workflowFolder, id, form, mode });
  const customise = noteWindowPart(options, "customise");
  const iconpicker = findNoteComponent(noteWindowPart(options, "content"), "iconpicker");
  closeNotePickerState(id);
  const ids = noteDropdownsClosed();
  delete ids.iconpicker;
  return JSON.stringify({ replace: { ids: { customise, iconpicker } }, update: { ids } });
}

// Gives the note the font size `choice`: a size in points, "bigger" or
// "smaller" (the next size in NOTE_FONT_SIZES), or "default" (none of its own).
// Updates the editor's font and the customise group, and in Preview reloads the
// page. Prints nothing when the size doesn't change.
function setFontSize(store, workflowFolder, context, id, form, choice) {
  if (!/^(\d+|bigger|smaller|default)$/.test(choice || "")) throw new Error(`Unknown font size: ${choice}`);
  const state = windowState(id);
  if (!state || state.form !== form) return;
  const mode = state.mode === "view" ? "view" : "edit";
  const before = noteWindowOptions(context, { workflowFolder, id, form, mode });
  let ownFontSize = null;
  if (choice === "bigger" || choice === "smaller") ownFontSize = steppedNoteFontSize(noteShownFontSize(before), choice === "bigger" ? 1 : -1);
  else if (choice !== "default") ownFontSize = noteOwnFontSize({ fontSize: Number(choice) });
  if (ownFontSize === before.ownFontSize) return;
  store.updateMeta(id, { fontSize: ownFontSize });
  updateNoteContext(id, form, { ownFontSize });
  const options = noteWindowOptions(Object.assign(context, { ownFontSize }), { workflowFolder, id, form, mode });
  const customise = noteWindowPart(options, "customise");
  const editor = findNoteComponent(noteWindowPart(options, "content"), "editor");
  closeNotePickerState(id);
  const ids = Object.assign(noteDropdownsClosed(), { editor: { font: editor.font } });
  if (mode === "view") {
    const note = store.read(id);
    ids.web = { src: writeNotePage(id, form, note ? note.text : "") };
  }
  return JSON.stringify({ replace: { ids: { customise } }, update: { ids } });
}

// The size a sticky window that has just opened is given (see launched): the
// collapsed height if it's collapsed; otherwise the default height if it
// opened no taller than a collapsed window, or nothing.
function stickyWindowSize(pid, collapsed) {
  const layout = noteCollapsedLayout();
  if (collapsed) return JSON.stringify({ window: { resize: { height: layout.height } } });
  const height = noteWindowHeight(pid);
  if (height !== null && height <= layout.height) return JSON.stringify({ window: { resize: { height: layout.defaultHeight } } });
}

// Collapses a sticky window to its top strip, or expands it (see "Collapsing"
// in dev/docs/window-ui.md). Does nothing in a quick view. A note changed
// elsewhere asks what to do instead of collapsing.
function toggleCollapsed(store, workflowFolder, context, id, form, text) {
  const state = windowState(id);
  if (form !== "sticky" || !state || state.form !== form) return;
  const mode = state.mode === "view" ? "view" : "edit";
  const layout = noteCollapsedLayout();
  const collapsing = !state.collapsed;
  let expandTo = null;
  if (collapsing) {
    if (mode === "edit") {
      const saved = saveEditorText(store, context, id, form, text);
      if (isConflict(saved)) return conflictPrompt(workflowFolder, context, id, form, state, saved);
    }
    const height = noteWindowHeight(state.pid);
    expandTo = height !== null && height > layout.height ? height : layout.defaultHeight;
  }
  const height = collapsing ? layout.height : noteCollapsedHeight({ collapsed: context.collapsed }) || layout.defaultHeight;
  store.updateMeta(id, { collapsed: expandTo });
  updateNoteContext(id, form, { collapsed: expandTo });
  writeNoteState(id, Object.assign(state, { collapsed: collapsing }));
  const note = store.read(id);
  const options = noteWindowOptions(Object.assign(context, { collapsed: expandTo }), { workflowFolder, id, form, mode });
  options.text = note ? note.text : "";
  const ids = { content: { hidden: collapsing }, customise: { hidden: collapsing }, actions: { hidden: collapsing } };
  if (closeNotePickerState(id)) Object.assign(ids, noteDropdownsClosed());
  if (!collapsing) {
    ids.collapsedtitle = { hidden: true };
    if (mode === "edit") ids.editor = { focus: true };
  }
  const actions = { update: { ids }, window: { resize: { height } } };
  // The title is replaced rather than updated, so it's laid out with its
  // text: Alfred UI doesn't measure a label again when an update changes it.
  if (collapsing) actions.replace = { ids: { collapsedtitle: noteWindowPart(options, "collapsedtitle") } };
  return JSON.stringify(actions);
}

// Prints the popupmenu of the window's actions (noteActionsMenu) for the window
// as it is: its mode, whether it's collapsed, and whether its note is blank or
// a checklist (the editor's `text` in Edit, the file's in Preview).
function actionsMenu(store, workflowFolder, id, form, text) {
  const state = windowState(id);
  if (!state || state.form !== form) return;
  const mode = state.mode === "view" ? "view" : "edit";
  const note = mode === "edit" ? null : store.read(id);
  const shown = mode === "edit" ? text : note ? note.text : "";
  const menu = noteActionsMenu({
    workflowFolder,
    note: escapeForAlfredUi(id),
    form,
    mode,
    collapsed: Boolean(state.collapsed),
    blank: isBlankText(shown),
    checklist: checklisterMark(workflowFolder, id, shown),
  });
  return JSON.stringify({ popupmenu: { src: "menuanchor", menu } });
}

// Mark as Checklist (`mark` "on") or Not a Checklist ("off").
function markChecklist(id, form, mark) {
  const state = windowState(id);
  if (!state || state.form !== form || (mark !== "on" && mark !== "off")) return;
  askChecklisterToMark(id, mark === "on");
}

// Share…, Copy as Rich Text and Copy as Markdown Text (`how` is "share",
// "copyrich" or "copytext"), on the note as it is on screen: each saves the
// editor's text first in Edit (a new note is saved then, as sharing it makes it
// worth keeping), and does nothing for a blank note. A note changed elsewhere
// asks what to do instead. Share names no view, as the menu opens at the
// window's top centre whatever it names.
function shareNote(store, workflowFolder, context, id, form, how, text) {
  const state = windowState(id);
  if (!state || state.form !== form) return;
  if (state.mode !== "view") {
    const saved = saveEditorText(store, context, id, form, text);
    if (isConflict(saved)) return conflictPrompt(workflowFolder, context, id, form, state, saved);
  }
  const note = store.read(id);
  if (!note || isBlankText(note.text)) return;
  if (how === "copyrich") {
    copyNoteAsRichText(workflowFolder, note.text);
    return;
  }
  if (how === "copytext") {
    copyNoteAsMarkdownText(note.text);
    return;
  }
  return JSON.stringify({ share: { src: store.notePath(id) } });
}

// Move to Trash: saves the editor's text in Edit, then moves the note to the
// Trash through Finder, or deletes it outright if it's blank or was never
// saved, and closes the window. The state is marked `trashed` first, so `quit`
// doesn't save the note back. A sticky window waits for the notification to be
// sent, as its helper is about to quit and macOS refuses an Apple event from
// one that has. If Finder fails, the error stops here and the window stays
// open. A note changed elsewhere asks what to do instead, and one deleted
// elsewhere just closes the window.
function trashNote(store, workflowFolder, context, id, form, text) {
  const state = windowState(id);
  if (!state || state.form !== form) return;
  const saved = state.mode !== "view" ? saveEditorText(store, context, id, form, text) : null;
  if (saved === "conflict") return conflictPrompt(workflowFolder, context, id, form, state, saved);
  if (saved === "gone") {
    writeNoteState(id, Object.assign(state, { gone: true }));
    return JSON.stringify(noteCloseAction(form).src);
  }
  if (!store.deleteIfEmpty(id)) {
    const note = store.read(id);
    const wait = form === "sticky";
    try {
      store.trash(id);
    } catch (e) {
      postNotesNotification(noteTrashFailedMessage(e), workflowVariable, { wait });
      throw e;
    }
    if (note) postNotesNotification(noteTrashedMessage(note.title), workflowVariable, { wait });
  }
  writeNoteState(id, Object.assign(state, { trashed: true }));
  return JSON.stringify(noteCloseAction(form).src);
}

// A task box was clicked in the page: ticks (`to` "x") or unticks ("o") the
// task on `line`, counting from 0, if the note still has the text the page was
// given; otherwise reloads the page with the note as it is now (see "Ticking
// task boxes" in dev/docs/view-mode.md). Does nothing without a Preview state
// of the window's form.
function tick(store, context, id, form, line, to) {
  if (to !== "x" && to !== "o") throw new Error(`Unknown tick: ${to}`);
  const state = windowState(id);
  if (!state || state.form !== form || state.mode !== "view") return;
  const note = store.read(id);
  const text = note ? note.text : "";
  const ticked = note && textHash(text) === context.textHash ? toggleNoteTask(text, line, to === "x") : null;
  if (ticked === null) {
    const src = writeNotePage(id, form, text);
    recordNoteWindowFile(store, id, form);
    return JSON.stringify({ update: { ids: { web: { src } } } });
  }
  store.save(id, ticked);
  writeNotePage(id, form, ticked);
  recordNoteWindowFile(store, id, form);
}

// Stick in a quick view: saves the editor's text, marks the view's state
// `stick`, and finishes with `stick_note` and `stick_mode` for the stick route;
// or asks what to do if the note changed elsewhere.
// It must save here, as Alfred runs the stick route without waiting for the
// view's `quit` (see "Sticking from a quick view" in dev/docs/windows.md).
function stick(store, workflowFolder, context, id, form, text) {
  const state = windowState(id);
  if (isEditorText(state, form, text)) {
    const saved = saveEditorText(store, context, id, form, text);
    if (isConflict(saved)) return conflictPrompt(workflowFolder, context, id, form, state, saved);
  }
  const mode = state && state.form === form ? state.mode : "";
  if (state && state.form === form) writeNoteState(id, Object.assign(state, { stick: true }));
  return JSON.stringify({ finish: { variables: { stick_note: escapeForAlfredUi(id), stick_mode: mode } } });
}

// Close and Unstick: marks the window's state `unstick` and closes the window,
// so its `quit` saves the note and then unsticks it.
function closeAndUnstick(id, form) {
  const state = windowState(id);
  if (form !== "sticky" || !state || state.form !== form) return;
  writeNoteState(id, Object.assign(state, { unstick: true }));
  return JSON.stringify(noteCloseAction(form).src);
}

// The window has closed. Saves the editor's text, if it's the editor's, then
// deletes the note and its bundles if it's empty, or records its mode (and, for
// a sticky window, `sticky`, unless it was Close and Unstick) in the sidecar.
//
// A quick view's state is removed. A sticky window's is kept for a while, so
// the note can be reopened if the session is ending (see "Reopening after a
// restart" in dev/docs/windows.md).
//
// A state of the other form is another window's, so a quick view that handed
// over to its sticky window leaves everything alone. The window of a note
// trashed, or deleted elsewhere and closed for it (`gone`), removes its state
// and bundles and saves nothing. A note changed elsewhere, with its question
// unanswered, keeps that change, and the editor's text is saved as a new note;
// one deleted elsewhere is saved again (see "Changes made elsewhere" in
// dev/docs/windows.md). A quick view finishing with Stick runs this alongside
// the stick route, so it never deletes the note and removes the state only if
// it's still its own (see "Sticking from a quick view" in
// dev/docs/windows.md).
function quit(store, context, id, form, text) {
  const state = windowState(id);
  if (state && state.form !== form) return;
  if (state && (state.trashed || state.gone)) {
    removeNoteState(id);
    removeNoteBundle(id);
    return;
  }
  if (isEditorText(state, form, text)) {
    const saved = saveEditorText(store, context, id, form, text);
    if (saved === "conflict") saveAsNewNote(store, id, form, text);
    else if (saved === "gone") store.save(id, text);
  }
  if (state && state.stick) {
    if (store.exists(id)) store.updateMeta(id, { mode: state.mode === "view" ? "view" : "edit" });
    else removeNoteBundle(id, form);
    const current = readNoteState(id);
    if (current && current.form === form) removeNoteState(id);
    return;
  }
  if (store.deleteIfEmpty(id)) {
    removeNoteState(id);
    removeNoteBundle(id, form === "quick" ? form : null);
    return;
  }
  const exists = store.exists(id);
  const sticky = form === "sticky" ? { sticky: state && state.unstick ? null : true } : {};
  if (state && exists) store.updateMeta(id, { mode: state.mode === "view" ? "view" : "edit", ...sticky });
  if (state && exists && form === "sticky" && !state.unstick) keepClosedNoteState(id, state);
  else removeNoteState(id);
}

// Saves `text` as a new note, for a window closing on a note changed
// elsewhere, and says so in a notification, naming the note it didn't
// replace. A sticky window waits for the notification to be sent, as its
// helper is about to quit; a quick view mustn't wait on Alfred.
function saveAsNewNote(store, id, form, text) {
  const newId = store.newId({ isTaken: (candidate) => isNoteIdInUse(candidate) });
  if (store.save(newId, text) !== "created") return;
  const note = store.read(id) || store.read(newId);
  postNotesNotification(noteUnsavedChangesMessage(note.title), workflowVariable, { wait: form === "sticky" });
}

// Whether `text`, a window's {value:editor.text}, is its editor's text, and so
// can be saved: only in Edit mode, since in View the editor is hidden and has
// the text it was last shown with, which ticks may have changed since. With no
// state (the window's `launched` failed), the mode is unknown, so only
// non-blank text counts (a window that opens in View has an empty editor). A
// state of the other form is another window's.
function isEditorText(state, form, text) {
  if (!state) return !isBlankText(text);
  return state.form === form && state.mode === "edit";
}

// The window's state (see "Window state" in lib.js), or null if there's none
// or it's a closed sticky window's, kept for reopening, which no open window
// acts on.
function windowState(id) {
  const state = readNoteState(id);
  return state && state.closed == null ? state : null;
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
