// Checklister's code with file access: the notes folder, reading checklists,
// saving a note, and state.json. Loaded with loadLib beside the shared
// note-files.js, text-rules.js, note-tasks.js and note-saving.js, so only function declarations at the top
// level are seen by other files, and no regular expression lookbehind (macOS
// 12's JavaScriptCore can't parse it). See "Scripts" in DEVELOPMENT.md.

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
// See "Finding the notes folder" in dev/docs/scratch-n-stick.md.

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
// if it can: "no-sns" unless it's installed and enabled, as its `stick`
// trigger does nothing while it's disabled, and "other-folder" unless the
// folder is its notes folder, as the trigger finds the note by ID there (see
// "Without Scratch'n'Stick" in dev/docs/scratch-n-stick.md).
function cantStickReason(folder, variable = workflowVariable) {
  const sns = snsNotesFolder(variable);
  if (!sns || workflowPlistValue(snsWorkflowFolder(variable), "disabled") === true) return "no-sns";
  return isSameFolder(sns.folder, folder) ? "" : "other-folder";
}

// Whether `folder` is the notes folder used while Checklister's setting is
// blank and Scratch'n'Stick isn't installed, which holds notes only if they
// were put there by hand.
function isDefaultNotesFolder(folder, variable = workflowVariable) {
  return folder === `${workflowDataFolder(null, variable)}/notes`;
}

// Whether two paths are one folder, compared as files rather than as text,
// so a path through a symlink or in another case matches. A folder that
// can't be read matches nothing.
function isSameFolder(a, b) {
  const identity = (path) => {
    const attributes = $.NSFileManager.defaultManager.attributesOfItemAtPathError($(path).stringByResolvingSymlinksInPath, null);
    if (attributes.isNil()) return null;
    return `${ObjC.unwrap(attributes.objectForKey("NSFileSystemNumber"))}:${ObjC.unwrap(attributes.objectForKey("NSFileSystemFileNumber"))}`;
  };
  const first = identity(a);
  return first !== null && first === identity(b);
}

// The name of the Mac's default app for the file at `path`, or null if it
// has none.
function defaultAppName(path) {
  ObjC.import("AppKit");
  const app = $.NSWorkspace.sharedWorkspace.URLForApplicationToOpenURL($.NSURL.fileURLWithPath(path));
  return app.isNil() ? null : $.NSFileManager.defaultManager.displayNameAtPath(app.path).js.replace(/\.app$/, "");
}

// The paths besides the notes folder `folder` whose modification times show a
// change to which notes folder is used, to whether Scratch'n'Stick can stick
// its notes, to the checklist marks, to the lists' badges, or to whether
// Scratch'n'Stick needs updating: state.json, Alfred's workflows folder
// (Scratch'n'Stick installed or removed), Scratch'n'Stick's prefs.plist, its
// sidecars' folder, its result icons' folder (see "Badges from
// Scratch'n'Stick" in dev/docs/icons.md) and its info.plist, which an update
// rewrites.
function checklistInputPaths(folder, variable = workflowVariable) {
  const paths = [checklistStatePath(variable)];
  const preferences = variable("alfred_preferences");
  if (!preferences) return paths;
  paths.push(`${expandPath(preferences)}/workflows`);
  const sns = snsWorkflowFolder(variable);
  if (sns) paths.push(`${sns}/prefs.plist`, `${folder}/${SNS_META_FOLDER}`, snsResultIconsFolder(variable), `${sns}/info.plist`);
  return paths;
}

// The first Scratch'n'Stick version whose windows handle a change made here
// (see "Scratch'n'Stick versions" in dev/docs/scratch-n-stick.md).
const SNS_MIN_VERSION = "1.1.0";

// The installed Scratch'n'Stick's { version, icon } when it's older than
// SNS_MIN_VERSION, or null, also when it isn't installed.
function snsUpdateNeeded(variable = workflowVariable) {
  const sns = snsWorkflowFolder(variable);
  if (!sns) return null;
  const version = workflowPlistValue(sns, "version");
  if (typeof version !== "string" || !isOlderVersion(version, SNS_MIN_VERSION)) return null;
  return { version, icon: `${sns}/icon.png` };
}

// Whether `version` (1.2, 1.2.3 or 1.2.3-beta.1) is older than `minimum`, by
// its numbers alone, so a pre-release of the minimum counts as the minimum.
function isOlderVersion(version, minimum) {
  const numbers = (v) => String(v).split(/[-+]/)[0].split(".").map((n) => parseInt(n, 10) || 0);
  const [a, b] = [numbers(version), numbers(minimum)];
  for (let i = 0; i < Math.max(a.length, b.length); i++) {
    if ((a[i] || 0) !== (b[i] || 0)) return (a[i] || 0) < (b[i] || 0);
  }
  return false;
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
  return workflowPlistValue(folder, "bundleid");
}

// A top-level value in a workflow's info.plist, or null.
function workflowPlistValue(folder, key) {
  const plist = $.NSDictionary.dictionaryWithContentsOfFile(`${folder}/info.plist`);
  const value = plist.isNil() ? plist : plist.objectForKey(key);
  return value.isNil() ? null : ObjC.unwrap(value);
}

function checklistCacheFolder(variable = workflowVariable) {
  const cache = variable("alfred_workflow_cache");
  if (!cache) throw new Error("alfred_workflow_cache isn't set");
  const folder = expandPath(cache);
  $.NSFileManager.defaultManager.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(folder, true, $(), null);
  return folder;
}

// ---------------------------------------------------------------------------
// Badges from Scratch'n'Stick
//
// A list shows its note's badge from Scratch'n'Stick's results, taken from
// the icons Scratch'n'Stick has drawn into its cache, or else the list icon
// in the note's colour. See "Badges from Scratch'n'Stick" in dev/docs/icons.md.

const SNS_META_FOLDER = ".scratchnstick";
const SNS_PALETTE_SLOTS = 6;

// Lucide's list-checks (see icons/LICENSE-lucide), as the grey list icons draw it.
const LIST_ICON_ELEMENTS =
  '<path d="M13 5h8"/><path d="M13 12h8"/><path d="M13 19h8"/><path d="m3 17 2 2 4-4"/><path d="m3 7 2 2 4-4"/>';

// A function giving, for a note ID, the path of its list's icon: the note's
// badge in Scratch'n'Stick's cache, else the list icon in its colour (the tint
// on a dark theme, the control colour on a light one, where the tint is too
// pale to see), or null for the grey list icon. `dark` says whether Alfred's
// theme is dark (alfredThemeIsDark). Always null unless `folder` is
// Scratch'n'Stick's notes folder.
function snsListIcons(folder, dark, variable = workflowVariable) {
  const sns = snsWorkflowFolder(variable);
  if (!sns || !isSameFolder(snsNotesFolder(variable).folder, folder)) return () => null;
  const settings = snsSettings(sns);
  const iconsFolder = snsResultIconsFolder(variable);
  const names = folderNames(iconsFolder);
  const listIcons = new Map();
  return (id) => {
    const meta = readJson(`${folder}/${SNS_META_FOLDER}/${id}.json`) || {};
    const colour = snsColour(settings, meta.colour, names);
    if (!colour) return null;
    const icon = typeof meta.icon === "string" && /^[a-z0-9-]+$/.test(meta.icon) ? meta.icon : null;
    const badge = icon && names.find((n) => n.startsWith(`badge-${icon}-${colour.tint}-`) && n.endsWith(".svg"));
    if (badge) return `${iconsFolder}/${badge}`;
    const shade = dark ? colour.tint : colour.control;
    if (!shade || !svgIconsSupported()) return null;
    if (!listIcons.has(shade)) listIcons.set(shade, colouredListIconFile(shade, variable));
    return listIcons.get(shade);
  };
}

function snsResultIconsFolder(variable = workflowVariable) {
  return `${workflowCacheFolder(SNS_BUNDLE_ID, variable)}/icons`;
}

// Scratch'n'Stick's User Configuration as it sees it, by variable: each
// setting from its prefs.plist, else the default in its info.plist.
function snsSettings(sns) {
  const settings = {};
  const info = $.NSDictionary.dictionaryWithContentsOfFile(`${sns}/info.plist`);
  const config = info.isNil() ? null : ObjC.deepUnwrap(info.objectForKey("userconfigurationconfig"));
  for (const item of Array.isArray(config) ? config : []) {
    if (item && item.config && item.config.default !== undefined) settings[item.variable] = String(item.config.default);
  }
  const prefs = readPlist(`${sns}/prefs.plist`) || {};
  for (const [name, value] of Object.entries(prefs)) {
    if (String(value).trim()) settings[name] = String(value);
  }
  return settings;
}

// The colours, { tint, control } as six hex digits in capitals, of the palette
// slot `slot` (a sidecar's `colour`), or of the default colour if it isn't a
// slot, from its `colour_<slot>` setting as Scratch'n'Stick reads it: the
// tint, then the control colour. A setting with only the tint takes the
// control colour Scratch'n'Stick worked out for it from the name of an icon
// in its cache (`names`), or null if there's none. Null if the setting has no
// hex colour, which Scratch'n'Stick shows as an error.
function snsColour(settings, slot, names) {
  const isSlot = (s) => /^[1-9]$/.test(String(s)) && Number(s) <= SNS_PALETTE_SLOTS;
  const chosen = isSlot(slot) ? slot : isSlot(settings.default_colour) ? settings.default_colour : 1;
  const hexes = [];
  for (const word of (settings[`colour_${chosen}`] || "").split(/[\s,]+/)) {
    if (/^#?[0-9a-f]{6}$/i.test(word)) hexes.push(word.replace(/^#/, "").toUpperCase());
    else if (/^#[0-9a-f]{3}$/i.test(word)) hexes.push(word.slice(1).replace(/./g, "$&$&").toUpperCase());
  }
  if (!hexes.length) return null;
  const tint = hexes[0];
  let control = hexes[1] || null;
  if (!control) {
    const drawn = new RegExp(`^(?:dot|badge-[a-z0-9-]+)-${tint}-([0-9A-F]{6})-`);
    const match = names.map((name) => drawn.exec(name)).find(Boolean);
    control = match ? match[1] : null;
  }
  return { tint, control };
}

// Whether Alfred can show an SVG result icon: macOS 13 or later, as macOS 12
// can't read SVG.
function svgIconsSupported() {
  return $.NSProcessInfo.processInfo.operatingSystemVersion.majorVersion >= 13;
}

// Whether Alfred's current theme is dark, as Scratch'n'Stick's
// noteQuickAppearance decides: the theme's appearanceMode (in its theme.json)
// if it has one, otherwise its background's luminance; light with no theme (a
// script run by hand).
function alfredThemeIsDark(variable = workflowVariable) {
  const preferences = variable("alfred_preferences");
  const theme = variable("alfred_theme");
  if (preferences && theme && !theme.includes("/")) {
    const file = readJson(`${expandPath(preferences)}/themes/${theme}/theme.json`);
    const root = file && Object.values(file).find((value) => value && typeof value === "object");
    if (root && root.appearanceMode === 2) return true;
    if (root && root.appearanceMode === 1) return false;
  }
  const match = /^rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)/.exec(variable("alfred_theme_background"));
  if (!match) return false;
  const [r, g, b] = match.slice(1, 4).map((c) => Math.min(255, Number(c)) / 255);
  return 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.5;
}

// The list icon drawn in `colour` (six hex digits), as the path of an SVG in
// Checklister's cache, written whenever it isn't the SVG this code draws; null
// if it can't be written, leaving the plain list icon.
function colouredListIconFile(colour, variable = workflowVariable) {
  const folder = `${checklistCacheFolder(variable)}/icons`;
  const path = `${folder}/list-${colour}.svg`;
  const svg =
    `<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 24 24" fill="none" ` +
    `stroke="#${colour}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round">${LIST_ICON_ELEMENTS}</svg>\n`;
  if (readText(path) === svg) return path;
  $.NSFileManager.defaultManager.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(folder, true, $(), null);
  return $(svg).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null) ? path : null;
}

// ---------------------------------------------------------------------------
// Checklists
//
// A checklist is { id, title, path, text, modified, items }, with `path` its
// file, `text` the note's text, `items` from parseChecklist and `modified`
// the file's modification time as a Date.

// The checklists in `folder`, most recently edited first: the notes marked as
// checklists in `state`, and any other note with a task box, which is one
// from now on (see "Which notes are checklists" in dev/docs/results.md). Notes marked as
// not checklists are skipped. Returns { lists, unmarked }, `unmarked` being
// the IDs of the lists with no mark yet, for setChecklistMarks to mark.
function readChecklists(folder, state, md) {
  const taskLine = new RegExp(noteTaskLine().source, "m");
  const lists = [];
  const unmarked = [];
  for (const { id, name } of noteFilesIn(folder)) {
    const mark = state.checklists[id];
    if (mark === false) continue;
    const path = `${folder}/${name}`;
    const note = readNoteFile(path);
    if (!note || (mark !== true && !taskLine.test(note.text))) continue;
    const items = parseChecklist(note.text, md);
    if (mark !== true) {
      if (!items.length) continue;
      unmarked.push(id);
    }
    lists.push({ id, title: noteSummary(note.text).title, path, text: note.text, modified: note.modified, items });
  }
  lists.sort((a, b) => b.modified - a.modified || (a.id < b.id ? 1 : a.id > b.id ? -1 : 0));
  return { lists, unmarked };
}

// The checklist in the note with this ID, whether or not it's marked as one,
// or null if the note has gone.
function readChecklist(folder, id, md) {
  if (!isNoteId(id)) return null;
  const path = `${folder}/${noteFileNameFor(folder, id)}`;
  const note = readNoteFile(path);
  if (!note) return null;
  return { id, title: noteSummary(note.text).title, path, text: note.text, modified: note.modified, items: parseChecklist(note.text, md) };
}

// The checklists from `read`, for `alltasks`, kept in the cache folder and
// reused while filter.sh's stamp of `paths`, the paths filter.js reports,
// shows nothing they depend on has changed (see "The checklists cache" in
// dev/docs/rerun.md). The stamp, in the variables `filter_stamp`,
// `filter_paths`, `filter_latest` and `filter_now`, is used only when it's of
// these same paths.
function cachedChecklists(paths, read, variable = workflowVariable) {
  const stamp = variable("filter_stamp");
  const joined = paths.join("\t");
  const stamped = stamp !== "" && variable("filter_paths") === joined;
  const path = `${checklistCacheFolder(variable)}/checklists.json`;
  const version = variable("alfred_workflow_version");
  if (stamped) {
    const saved = readJson(path);
    // As in filter.sh, a time in the second the cache was made could change
    // again within that second, unseen.
    if (saved && saved.version === version && saved.paths === joined && saved.stamp === stamp && Number(variable("filter_latest")) < saved.made) {
      return saved.lists;
    }
  }
  const lists = read();
  if (stamped) {
    const saved = { version, paths: joined, stamp, made: Number(variable("filter_now")), lists };
    $(JSON.stringify(saved)).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null);
  }
  return lists;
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
// for a note marked as a checklist and false for one marked as not.
// Scratch'n'Stick reads it, so its format is an interface (see "Other
// workflows" in DEVELOPMENT.md). Only Checklister writes it, whole
// and atomically, and only through setChecklistMarks.

// Marks each note in `ids` as a checklist (`isChecklist` true) or as not one.
// With `onlyUnmarked`, for automatic marks, a note that already has a mark
// keeps it. The file is read again just before it's written, so a mark set by
// another run since the caller read it is kept: a mark set by hand isn't made
// again by the next run, as an automatic one is. Returns whether it wrote.
function setChecklistMarks(ids, isChecklist, { onlyUnmarked = false } = {}, variable = workflowVariable) {
  const state = readChecklistState(variable);
  let changed = false;
  for (const id of ids) {
    const mark = state.checklists[id];
    if (mark === isChecklist || (onlyUnmarked && typeof mark === "boolean")) continue;
    state.checklists[id] = isChecklist;
    changed = true;
  }
  if (changed) writeChecklistState(state, variable);
  return changed;
}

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
