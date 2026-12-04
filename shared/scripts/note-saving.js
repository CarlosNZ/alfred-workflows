// Saving a note: writing a file atomically, and the save lock's file lock.
// Shared by Scratch'n'Stick and Checklister, which save the same notes and so
// must write them the same way and take the same lock. See "Saving" and
// "Locks" in Scratch'n'Stick's dev/docs/storage.md.
//
// Loaded in JXA with loadLib, so only function declarations at the top level
// are seen by other files (a top-level const stays private to this one), and
// no regular expression lookbehind (macOS 12's JavaScriptCore can't parse it).

ObjC.import("Foundation");

// ---------------------------------------------------------------------------
// Files

// Writes `text` as UTF-8 to `path` so that no reader ever sees a partial file:
// the text goes to a hidden temporary file in the same folder, which then
// replaces the original. replaceItemAtURL keeps the original's birth time,
// permissions and extended attributes (Finder tags); Cocoa's own atomic write
// doesn't (tested). When several saves race, the last one to finish wins
// whole. The temporary file is written as data, not a string, so no
// com.apple.TextEncoding attribute is added. It's named
// `.scratchnstick-save-…` in either workflow, as Scratch'n'Stick sweeps
// leftover ones by that name.
function writeFileAtomically(path, text) {
  writeDataAtomically(path, $(text).dataUsingEncoding($.NSUTF8StringEncoding));
}

// As writeFileAtomically, for NSData (an image's, say).
function writeDataAtomically(path, data) {
  const fm = $.NSFileManager.defaultManager;
  const folder = $(path).stringByDeletingLastPathComponent.js;
  const temp = `${folder}/.scratchnstick-save-${$.NSUUID.UUID.UUIDString.js}.tmp`;
  if (!data.writeToFileAtomically(temp, false)) throw new Error(`Can't write ${temp}`);
  const error = $();
  let done = false;
  if (!fm.fileExistsAtPath(path)) {
    done = fm.moveItemAtPathToPathError(temp, path, error);
  }
  // Also covers a new file another save created after the check above.
  if (!done && fm.fileExistsAtPath(path)) {
    done = fm.replaceItemAtURLWithItemAtURLBackupItemNameOptionsResultingItemURLError(
      $.NSURL.fileURLWithPath(path),
      $.NSURL.fileURLWithPath(temp),
      $(), // no backup: $() is nil, while null would be NSNull, which crashes it
      0,
      null,
      error,
    );
  }
  if (!done) {
    fm.removeItemAtPathError(temp, null);
    throw new Error(`Can't save ${path}: ${errorText(error)}`);
  }
}

// Makes `folder` if it doesn't exist. Without `createParents`, its parent
// must exist already.
function ensureFolder(folder, createParents) {
  const fm = $.NSFileManager.defaultManager;
  const isFolder = Ref();
  if (fm.fileExistsAtPathIsDirectory(folder, isFolder)) {
    if (!isFolder[0]) throw new Error(`Not a folder: ${folder}`);
    return;
  }
  if (!createParents) {
    const parent = $(folder).stringByDeletingLastPathComponent.js;
    if (!fm.fileExistsAtPath(parent)) throw new Error(`Can't create ${folder}: ${parent} doesn't exist`);
  }
  const error = $();
  if (!fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(folder, createParents, $(), error)) {
    // Another process may have created it since the check above.
    if (fm.fileExistsAtPathIsDirectory(folder, isFolder) && isFolder[0]) return;
    throw new Error(`Can't create ${folder}: ${errorText(error)}`);
  }
}

// The description of an NSError from an out-parameter. Pass `$()` as the
// parameter, not `Ref()`: reading an NSError back from a Ref crashes
// osascript (tested on moveItemAtPath and copyItemAtPath).
function errorText(error) {
  return error && !error.isNil() ? error.localizedDescription.js : "unknown error";
}

// ---------------------------------------------------------------------------
// Locks
//
// A lock is a file locked with flock(2), which is released when its process
// exits, however it exits. See "Locks" in Scratch'n'Stick's
// dev/docs/storage.md.

const LOCK_EX = 2;
const LOCK_NB = 4;
const LOCK_UN = 8;

// Takes the lock at `path`, creating the file and its folder if needed, and
// returns its handle for releaseFileLock, or null if another process still
// holds it after `timeout` ms (0 tries once). The file is created by
// writing in place, never replaced: a process holding the lock holds it on
// the file as it is, so a replaced file would be a second lock.
function takeFileLock(path, { timeout = 0 } = {}) {
  ObjC.bindFunction("flock", ["int", ["int", "int"]]);
  const fm = $.NSFileManager.defaultManager;
  if (!fm.fileExistsAtPath(path)) {
    ensureFolder($(path).stringByDeletingLastPathComponent.js, true);
    $.NSData.data.writeToFileAtomically(path, false);
  }
  const handle = $.NSFileHandle.fileHandleForUpdatingAtPath(path);
  if (handle.isNil()) throw new Error(`Can't open the lock ${path}`);
  const start = Date.now();
  while ($.flock(handle.fileDescriptor, LOCK_EX | LOCK_NB) !== 0) {
    if (Date.now() - start >= timeout) {
      handle.closeFile;
      return null;
    }
    delay(0.01);
  }
  return handle;
}

function releaseFileLock(handle) {
  if (handle === null) return;
  ObjC.bindFunction("flock", ["int", ["int", "int"]]);
  $.flock(handle.fileDescriptor, LOCK_UN);
  handle.closeFile;
}
