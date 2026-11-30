#!/usr/bin/osascript -l JavaScript

// Pulse script for a city's detail view: prints the JSON update that fills in
// the view, run when the view opens and every few seconds while it's open
// (pulseIsFast).
//
// It's run through the link to it in the city's package (see panel.zsh, and
// inlinePackages in lib/detail.js): the package, the folder the link is in,
// holds the city's record in city.json, and the link resolves to the workflow
// folder, which holds lib/. The package is in panels/ in the workflow's cache
// folder, with shown-time.json, the time the results last showed
// (saveShownTime in lib/detail.js), and next to images/, which holds the
// city's picture. An inline view still waiting for its picture starts a fetch
// for its city (startViewPictureFetch in lib/pictures.js); panel.zsh starts a
// detail window's.
//
// With the arguments `ui <picture> <clockChange> <buttons> <cornerRadius>
// <transparency>`, it prints that variant of a detail window's ui.json instead
// (see lib/panel.js), for panel.zsh. <picture>, <clockChange> and <buttons>
// are 1 or 0, and <cornerRadius> and <transparency> whole numbers, which
// panel.zsh checks.
//
// With the argument `open-picture`, run by a click on the city's picture, it
// opens the picture's page: its Commons file page or a custom picture's URL,
// or shows a custom picture's file in Finder (pictureClick in
// lib/pictures.js).

ObjC.import("Foundation");
ObjC.import("CoreFoundation");
ObjC.import("AppKit");

const LIBS = ["lib/cities.js", "lib/time.js", "lib/sun.js", "lib/format.js", "lib/pictures.js", "lib/detail.js", "lib/panel.js"];

function run(argv) {
  const { packageDir, workflowDir } = scriptFolders();
  $.NSFileManager.defaultManager.changeCurrentDirectoryPath(workflowDir);
  LIBS.forEach(loadLib);

  if (argv[0] === "ui") {
    const [picture, clockChange, buttons, cornerRadius, transparency] = argv.slice(1);
    const windowPrefs = { buttons: buttons === "1", cornerRadius: Number(cornerRadius), transparency: Number(transparency) };
    if ([windowPrefs.cornerRadius, windowPrefs.transparency].some(isNaN)) {
      throw new Error("ui needs <picture> <clockChange> <buttons> <cornerRadius> <transparency>");
    }
    const variant = { launch: "window", picture: picture === "1", clockChange: clockChange === "1", windowPrefs, windowKey: "" };
    return JSON.stringify(panelUi(variant), null, 2);
  }

  if (argv[0] === "open-picture") return openPicture(packageDir);

  const saved = readJson(`${packageDir}/city.json`);
  if (!saved) return JSON.stringify({});
  // The time, the settings the text depends on and the Mac's zone as the
  // results last had them, including the testing overrides (WCC_NOW and WCC_TZ),
  // which this process doesn't see.
  const shown = readJson(`${packageDir}/../shown-time.json`) || {};
  useSavedSettings(shown.settings);
  const now = currentTime(shown.testNow);
  const typed = shown.typed || null;
  const moment = detailMoment(typed, now);
  const macZone = shown.testTimeZone || macTimeZone();
  const info = describeCity(saved.city, moment, { isLocal: saved.isLocal, now, macZone });
  const imagesDir = imagesDirOf(packageDir);
  const slug = citySlug(saved.city);
  const picture = pictureState(imagesDir, slug);
  if (picture.state === "shown") picture.details = pictureDetails(imagesDir, slug);
  if (picture.state === "loading" && !isWindowPackage(packageDir)) startViewPictureFetch(packageDir, workflowDir);
  const ui = readJson(`${packageDir}/ui.json`);
  const update = detailUpdate(info, {
    typed,
    meeting: Boolean(shown.meeting),
    now,
    picture,
    iconsDir: `${workflowDir}/icons`,
    layout: { picture: layoutHasComponent(ui, "picture") },
  });
  const pulse = pulseSettings(pulseIsFast(packageDir, picture));
  return JSON.stringify({ ...update, ...windowResize(packageDir, ui), pulse });
}

// Whether the view pulses fast (see pulseSettings in lib/panel.js): while
// there's something to follow closely, its picture arriving or the results'
// time or mode changing as a query is typed (shown-time.json written in the
// last FOLLOW_RESULTS_MS). Otherwise slow, as the text changes on the minute.
// Alfred applies the change a run late (see "The pulse" in DEVELOPMENT.md).
const FOLLOW_RESULTS_MS = 30000;

function pulseIsFast(packageDir, picture) {
  if (picture.state === "loading") return true;
  return Date.now() - modificationTime(`${packageDir}/../shown-time.json`) < FOLLOW_RESULTS_MS;
}

// Opens the city's picture's page, or shows its file in Finder (see
// pictureClick in lib/pictures.js), and prints no JSON Action, so the view
// stays as it is.
function openPicture(packageDir) {
  const saved = readJson(`${packageDir}/city.json`);
  const click = saved && pictureClick(pictureDetails(imagesDirOf(packageDir), citySlug(saved.city)));
  const workspace = $.NSWorkspace.sharedWorkspace;
  if (click && click.reveal) {
    workspace.activateFileViewerSelectingURLs($([$.NSURL.fileURLWithPath(click.reveal)]));
    return JSON.stringify({});
  }
  const url = click && $.NSURL.URLWithString(click.url);
  if (url && !url.isNil()) workspace.openURL(url);
  else console.log(`No page to open for the picture: ${click && click.url}`);
  return JSON.stringify({});
}

// The picture cache, next to the panels/ folder that holds the package.
function imagesDirOf(packageDir) {
  return $(`${packageDir}/../../images`).stringByStandardizingPath.js;
}

// Whether the package is a detail window's, named …-window.alfredui (see
// panel.zsh), not an inline view's.
function isWindowPackage(packageDir) {
  return packageDir.endsWith("-window.alfredui");
}

// For a detail window, a JSON Action giving it the size in its layout (`ui`,
// the package's ui.json): frameautosave restores the window's saved size over
// the size in its layout, which would keep the size of whichever layout it
// last had. The layout is the one the window opened with, since panel.zsh
// doesn't relink an open window's. Never for the inline view, which would
// resize Alfred's own window.
function windowResize(packageDir, ui) {
  if (!isWindowPackage(packageDir)) return {};
  const window = ui && ui.window;
  return window && window.size ? { window: { resize: windowSizeFromLayout(window) } } : {};
}

// The folder this script was run from (through the link), and the folder of
// the file it links to. osascript's arguments are its own path, "-l",
// "JavaScript", then the script's path, which may be relative to the working
// directory.
function scriptFolders() {
  const path = ObjC.deepUnwrap($.NSProcessInfo.processInfo.arguments)[3];
  const url = $.NSURL.fileURLWithPath(path);
  return {
    packageDir: url.URLByDeletingLastPathComponent.path.js,
    workflowDir: url.URLByResolvingSymlinksInPath.URLByDeletingLastPathComponent.path.js,
  };
}

function readJson(path) {
  const text = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null);
  return text.isNil() ? null : JSON.parse(text.js);
}

// Runs a file from lib/ in the global scope, as results.js does (see loadLib
// there).
function loadLib(file) {
  const source = $.NSString.stringWithContentsOfFileEncodingError(file, $.NSUTF8StringEncoding, null);
  if (source.isNil()) throw new Error(`Can't load ${file}`);
  (0, eval)(source.js);
}
