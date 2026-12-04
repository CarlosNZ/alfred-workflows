// Checklister's code with file access: the notes folder, reading checklists,
// saving a note, and state.json. Loaded with loadLib beside the shared
// note-files.js, text-rules.js, note-tasks.js and note-saving.js, so only function declarations at the top
// level are seen by other files, and no regular expression lookbehind (macOS
// 12's JavaScriptCore can't parse it). See "Structure" in DESIGN.md.

ObjC.import("Foundation");

const SNS_BUNDLE_ID = "net.smithnz.carl.scratchnstick";

// A workflow variable from the environment, or "" when it isn't set.
function workflowVariable(name) {
  const value = $.NSProcessInfo.processInfo.environment.objectForKey(name);
  return value.isNil() ? "" : value.js;
}

function expandPath(path) {
  return $(path).stringByExpandingTildeInPath.stringByStandardizingPath.js;
}

// ---------------------------------------------------------------------------
// The notes folder
//
// See "Finding the notes folder" in DESIGN.md.

// The notes folder: Checklister's notes_folder setting, else Scratch'n'Stick's
// notes folder if it's installed, else notes/ in Checklister's data folder. A
// folder set in either workflow's settings must exist: if it doesn't, the
// error thrown has `missingFolder` set to its path. A default folder that
// doesn't exist yet has no notes.
function checklistNotesFolder(variable = workflowVariable) {
  const own = variable("notes_folder").trim();
  if (own) return existingFolder(expandPath(own));
  const sns = snsNotesFolder(variable);
  if (sns) return sns.configured ? existingFolder(sns.folder) : sns.folder;
  return `${workflowDataFolder(null, variable)}/notes`;
}

// Scratch'n'Stick's notes folder, { folder, configured }, `configured` true
// when it's set in its settings, or null if it isn't installed.
function snsNotesFolder(variable = workflowVariable) {
  const sns = snsWorkflowFolder(variable);
  if (!sns) return null;
  const prefs = readPlist(`${sns}/prefs.plist`) || {};
  const configured = typeof prefs.notes_folder === "string" ? prefs.notes_folder.trim() : "";
  if (configured) return { folder: expandPath(configured), configured: true };
  return { folder: `${workflowDataFolder(SNS_BUNDLE_ID, variable)}/notes`, configured: false };
}

// Why Scratch'n'Stick can't stick a note from `folder` to the desktop, or ""
// if it can: it must be installed, and the folder must be its notes folder.
function cantStickReason(folder, variable = workflowVariable) {
  const sns = snsNotesFolder(variable);
  if (!sns) return "Needs Scratch'n'Stick";
  return sns.folder === folder ? "" : "Only for notes in Scratch'n'Stick's notes folder";
}

// The paths besides the notes folder whose modification times show a change
// to which notes folder is used, to whether Scratch'n'Stick can stick its
// notes, or to the checklist marks: state.json, Alfred's workflows folder
// (Scratch'n'Stick installed or removed) and Scratch'n'Stick's prefs.plist.
function checklistInputPaths(variable = workflowVariable) {
  const paths = [checklistStatePath(variable)];
  const preferences = variable("alfred_preferences");
  if (!preferences) return paths;
  paths.push(`${expandPath(preferences)}/workflows`);
  const sns = snsWorkflowFolder(variable);
  if (sns) paths.push(`${sns}/prefs.plist`);
  return paths;
}

function existingFolder(folder) {
  const isFolder = Ref();
  if (!$.NSFileManager.defaultManager.fileExistsAtPathIsDirectory(folder, isFolder)) {
    const error = new Error(`Missing notes folder: ${folder}`);
    error.missingFolder = folder;
    throw error;
  }
  if (!isFolder[0]) throw new Error(`Not a folder: ${folder}`);
  return folder;
}

// The data folder of the workflow with this bundle ID, or Checklister's own
// with null: Alfred keeps them side by side.
function workflowDataFolder(bundleId, variable = workflowVariable) {
  const data = variable("alfred_workflow_data");
  if (!data) throw new Error("alfred_workflow_data isn't set");
  const own = expandPath(data);
  return bundleId ? `${$(own).stringByDeletingLastPathComponent.js}/${bundleId}` : own;
}

// Scratch'n'Stick's folder in Alfred's workflows folder, enabled or not, or
// null if it isn't installed. Finding it reads every workflow's info.plist,
// so the answer is cached with the workflows folder's modification time,
// which changes when a workflow is added or removed; a cached folder is
// checked to still be Scratch'n'Stick's.
function snsWorkflowFolder(variable = workflowVariable) {
  const preferences = variable("alfred_preferences");
  if (!preferences) return null;
  const workflows = `${expandPath(preferences)}/workflows`;
  const cachePath = `${checklistCacheFolder(variable)}/sns-workflow.json`;
  const stamp = modificationTime(workflows);
  const cached = readJson(cachePath);
  if (cached && cached.folder && workflowBundleId(cached.folder) === SNS_BUNDLE_ID) return cached.folder;
  if (cached && cached.folder === null && cached.stamp === stamp) return null;
  const name = folderNames(workflows).find((entry) => workflowBundleId(`${workflows}/${entry}`) === SNS_BUNDLE_ID);
  const folder = name ? `${workflows}/${name}` : null;
  writeJson(cachePath, { folder, stamp });
  return folder;
}

function workflowBundleId(folder) {
  const plist = $.NSDictionary.dictionaryWithContentsOfFile(`${folder}/info.plist`);
  const id = plist.isNil() ? plist : plist.objectForKey("bundleid");
  return id.isNil() ? null : ObjC.unwrap(id);
}

function checklistCacheFolder(variable = workflowVariable) {
  const cache = variable("alfred_workflow_cache");
  if (!cache) throw new Error("alfred_workflow_cache isn't set");
  const folder = expandPath(cache);
  $.NSFileManager.defaultManager.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(folder, true, $(), null);
  return folder;
}

// ---------------------------------------------------------------------------
// Checklists
//
// A checklist is { id, title, modified, items }, with `items` from
// parseChecklist and `modified` the file's modification time as a Date.

// The checklists in `folder`, most recently edited first: the notes marked as
// checklists in `state`, and any other note with a task box, which marks it
// (see "Which notes are checklists" in DESIGN.md). Notes marked as not
// checklists are skipped. Changes `state` in place; returns { lists, marked },
// with `marked` true if it did.
function readChecklists(folder, state, md) {
  const taskLine = new RegExp(noteTaskLine().source, "m");
  const lists = [];
  let marked = false;
  for (const { id, name } of noteFilesIn(folder)) {
    const mark = state.checklists[id];
    if (mark === false) continue;
    const note = readNoteFile(`${folder}/${name}`);
    if (!note || (mark !== true && !taskLine.test(note.text))) continue;
    const items = parseChecklist(note.text, md);
    if (mark !== true) {
      if (!items.length) continue;
      state.checklists[id] = true;
      marked = true;
    }
    lists.push({ id, title: noteSummary(note.text).title, modified: note.modified, items });
  }
  lists.sort((a, b) => b.modified - a.modified || (a.id < b.id ? 1 : a.id > b.id ? -1 : 0));
  return { lists, marked };
}

// The checklist in the note with this ID, whether or not it's marked as one,
// or null if the note has gone.
function readChecklist(folder, id, md) {
  if (!isNoteId(id)) return null;
  const note = readNoteFile(`${folder}/${noteFileNameFor(folder, id)}`);
  if (!note) return null;
  return { id, title: noteSummary(note.text).title, modified: note.modified, items: parseChecklist(note.text, md) };
}

// A regular file's { text, modified }, or null if it's missing or unreadable.
function readNoteFile(path) {
  const attributes = $.NSFileManager.defaultManager.attributesOfItemAtPathError(path, null);
  if (attributes.isNil() || attributes.objectForKey("NSFileType").js !== "NSFileTypeRegular") return null;
  const text = readText(path);
  if (text === null) return null;
  return { text, modified: new Date(attributes.objectForKey("NSFileModificationDate").timeIntervalSince1970 * 1000) };
}

// ---------------------------------------------------------------------------
// Saving

const SAVE_LOCK_TIMEOUT = 2000;

// Changes the note with this ID under the save lock: reads it, passes its text
// to `change`, and saves what that returns, unless it's null or the same
// text. Returns whether it saved. Reading under the lock means a sticky
// window's save, which checks the file first, can't be lost (see "Changes
// made elsewhere" in Scratch'n'Stick's dev/docs/windows.md). Throws, saving
// nothing, if the lock is held for longer than SAVE_LOCK_TIMEOUT: unlike
// Scratch'n'Stick, which saves without it then, all this loses is a keypress.
function changeChecklistNote(folder, id, change, variable = workflowVariable) {
  if (!isNoteId(id)) return false;
  const lock = takeFileLock(checklistSaveLockPath(variable), { timeout: SAVE_LOCK_TIMEOUT });
  if (lock === null) throw new Error("The save lock is busy");
  try {
    const path = `${folder}/${noteFileNameFor(folder, id)}`;
    const note = readNoteFile(path);
    if (!note) return false;
    const text = change(note.text);
    if (text === null || text === note.text) return false;
    writeFileAtomically(path, text);
    return true;
  } finally {
    releaseFileLock(lock);
  }
}

// The save lock: Scratch'n'Stick's, `locks/save` in its cache folder, while
// it's installed, whichever notes folder is in use, so the two never save at
// once; otherwise Checklister's own.
function checklistSaveLockPath(variable = workflowVariable) {
  const cache = snsWorkflowFolder(variable) ? workflowCacheFolder(SNS_BUNDLE_ID, variable) : checklistCacheFolder(variable);
  return `${cache}/locks/save`;
}

// The cache folder of the workflow with this bundle ID: Alfred keeps them
// side by side.
function workflowCacheFolder(bundleId, variable = workflowVariable) {
  return `${$(checklistCacheFolder(variable)).stringByDeletingLastPathComponent.js}/${bundleId}`;
}

// ---------------------------------------------------------------------------
// state.json
//
// Checklister's own record in its data folder: `checklists`, by note ID, true
// for a note marked as a checklist and false for one marked as not. Only
// Checklister writes it, whole and atomically; two runs racing can lose a new
// automatic mark, which the next run makes again.

function readChecklistState(variable = workflowVariable) {
  const state = readJson(checklistStatePath(variable)) || {};
  if (!state.checklists || typeof state.checklists !== "object") state.checklists = {};
  return state;
}

function writeChecklistState(state, variable = workflowVariable) {
  const path = checklistStatePath(variable);
  $.NSFileManager.defaultManager.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(
    $(path).stringByDeletingLastPathComponent.js,
    true,
    $(),
    null,
  );
  writeJson(path, state);
}

function checklistStatePath(variable = workflowVariable) {
  return `${workflowDataFolder(null, variable)}/state.json`;
}

// ---------------------------------------------------------------------------
// Files

// The JSON object in a file, or null if it's missing or isn't one.
function readJson(path) {
  const text = readText(path);
  if (text === null) return null;
  try {
    const value = JSON.parse(text);
    return value && typeof value === "object" && !Array.isArray(value) ? value : null;
  } catch (e) {
    return null;
  }
}

// Writes `value` as JSON, replacing the file whole, so a reader never sees
// half of it.
function writeJson(path, value) {
  const text = $(JSON.stringify(value, null, 2) + "\n");
  if (!text.writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null)) throw new Error(`Can't write ${path}`);
}

function readPlist(path) {
  const plist = $.NSDictionary.dictionaryWithContentsOfFile(path);
  return plist.isNil() ? null : ObjC.deepUnwrap(plist);
}

// A file or folder's modification time in seconds, or null if it's missing.
function modificationTime(path) {
  const attributes = $.NSFileManager.defaultManager.attributesOfItemAtPathError(path, null);
  return attributes.isNil() ? null : attributes.objectForKey("NSFileModificationDate").timeIntervalSince1970;
}
