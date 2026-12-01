#!/usr/bin/osascript -l JavaScript

// Moves an Alfred UI window that's opening back to the screen it was left
// on: argv[0] is its package's path, as Alfred opened it, and argv[1] its
// saved frame as AppKit saved it, read before the window opened. Started in
// the background by place-window.sh. See shared/docs/window-positions.md in
// the alfred-workflows repo.
//
// Copied from the repo's shared/scripts by `bin/wf sync-scripts`: edit it
// there, not in a workflow.

ObjC.import("Foundation");
ObjC.import("AppKit");
ObjC.import("CoreGraphics");
ObjC.import("ApplicationServices");
ObjC.import("unistd");

const WAIT_SECONDS = 10;
const POLL_MICROSECONDS = 30000;
const ATTEMPTS = 5;

function run(argv) {
  // Leaves the process group, so nothing that stops the script that started
  // it stops this.
  $.setsid();
  const [bundlePath, savedFrame] = argv;
  if (!bundlePath) throw new Error("Give the package's path and its saved frame");
  const point = restorePoint(parseSavedFrame(savedFrame), screenFrames());
  if (!point) return;
  ObjC.bindFunction("AXIsProcessTrusted", ["bool", []]);
  if (!$.AXIsProcessTrusted()) return;

  const deadline = Date.now() + WAIT_SECONDS * 1000;
  let pid = null;
  let bounds = null;
  while (Date.now() < deadline) {
    if (pid === null) pid = alfredUiProcess(bundlePath);
    if (pid !== null) bounds = windowBounds(pid);
    if (bounds) break;
    $.usleep(POLL_MICROSECONDS);
  }
  // AppKit may still be placing the window when it first shows.
  for (let attempt = 0; bounds && attempt < ATTEMPTS; attempt++) {
    if (Math.abs(bounds.X - point.x) < 1 && Math.abs(bounds.Y - point.y) < 1) return;
    if (!moveWindow(pid, point.x, point.y)) return;
    $.usleep(100000);
    bounds = windowBounds(pid);
  }
}

// A saved frame's text (the window's x, y, width and height, then its
// screen's visible frame, in AppKit's coordinates), as { window, screen },
// each { x, y, width, height }, or null if it isn't one.
function parseSavedFrame(text) {
  const numbers = String(text || "")
    .trim()
    .split(/\s+/)
    .map(Number);
  if (numbers.length !== 8 || !numbers.every(isFinite)) return null;
  const rect = ([x, y, width, height]) => ({ x, y, width, height });
  const window = rect(numbers.slice(0, 4));
  const screen = rect(numbers.slice(4));
  if (!(window.width > 0 && window.height > 0 && screen.width > 0 && screen.height > 0)) return null;
  return { window, screen };
}

// The frames of the connected screens, { x, y, width, height } in AppKit's
// coordinates, the primary screen (with its origin at 0, 0) first.
function screenFrames() {
  const screens = $.NSScreen.screens;
  const frames = [];
  for (let i = 0; i < screens.count; i++) {
    const { origin, size } = screens.objectAtIndex(i).frame;
    frames.push({ x: origin.x, y: origin.y, width: size.width, height: size.height });
  }
  return frames;
}

// Where a window saved as `saved` (see parseSavedFrame) belongs, as its top
// left in the Accessibility API's coordinates (from the top left of the
// primary screen, downwards), given the connected screens' frames (see
// screenFrames); or null if it has nowhere to go back to: its screen isn't
// connected, as when the screens are arranged differently, so the saved
// coordinates no longer point at it. A screen counts as the saved one if its
// frame holds the saved visible frame (which changes with the menu bar and
// Dock), and the window's centre.
function restorePoint(saved, screens) {
  if (!saved || !screens.length) return null;
  const within = (inner, outer) =>
    inner.x >= outer.x - 1 &&
    inner.y >= outer.y - 1 &&
    inner.x + inner.width <= outer.x + outer.width + 1 &&
    inner.y + inner.height <= outer.y + outer.height + 1;
  const { window, screen } = saved;
  const centre = { x: window.x + window.width / 2, y: window.y + window.height / 2, width: 0, height: 0 };
  if (!screens.some((frame) => within(screen, frame) && within(centre, frame))) return null;
  const primary = screens[0];
  return { x: Math.round(window.x), y: Math.round(primary.y + primary.height - (window.y + window.height)) };
}

// The process ID of the Alfred UI helper launched with the package at
// `bundlePath`, or null if there's none: Alfred launches one per window,
// with the package's path as its first argument.
function alfredUiProcess(bundlePath) {
  const task = $.NSTask.alloc.init;
  task.launchPath = "/bin/ps";
  task.arguments = $(["-axww", "-o", "pid=,args="]);
  const pipe = $.NSPipe.pipe;
  task.standardOutput = pipe;
  task.standardError = $.NSFileHandle.fileHandleWithNullDevice;
  task.launch;
  const data = pipe.fileHandleForReading.readDataToEndOfFile;
  task.waitUntilExit;
  const lines = $.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding).js.split("\n");
  const helper = "/Alfred UI.app/Contents/MacOS/Alfred UI ";
  for (const line of lines) {
    const match = line.match(/^\s*(\d+)\s+(.*)$/);
    const at = match ? match[2].indexOf(helper) : -1;
    if (at < 0) continue;
    const args = match[2].slice(at + helper.length);
    if (args === bundlePath || args.startsWith(`${bundlePath} `)) return Number(match[1]);
  }
  return null;
}

// The bounds of the window of the process `pid` that's on screen ({ X, Y,
// Width, Height }, from the top left of the primary screen), or null if it
// has none. CoreGraphics gives them without any permission.
function windowBounds(pid) {
  const onScreenOnly = 1;
  const windows = ObjC.deepUnwrap(ObjC.castRefToObject($.CGWindowListCopyWindowInfo(onScreenOnly, 0))) || [];
  const window = windows.find((w) => w.kCGWindowOwnerPID === pid && w.kCGWindowLayer === 0 && w.kCGWindowBounds);
  return window ? window.kCGWindowBounds : null;
}

// Moves the first window of the process `pid` so its top left is at `x`,
// `y`, through the Accessibility API. Returns whether it could.
function moveWindow(pid, x, y) {
  ObjC.bindFunction("AXUIElementCreateApplication", ["id", ["int"]]);
  ObjC.bindFunction("AXUIElementCopyAttributeValue", ["int", ["id", "id", "id *"]]);
  ObjC.bindFunction("AXUIElementSetAttributeValue", ["int", ["id", "id", "id"]]);
  ObjC.bindFunction("AXValueCreate", ["id", ["int", "void *"]]);
  const windows = Ref();
  if ($.AXUIElementCopyAttributeValue($.AXUIElementCreateApplication(pid), $("AXWindows"), windows) !== 0) return false;
  if (!windows[0] || windows[0].count === 0) return false;
  // AXValueCreate reads the point from a pointer, which JXA can't make from a
  // struct; an NSValue copies the point's bytes into a buffer instead.
  const point = $.NSMutableData.dataWithLength(16);
  $.NSValue.valueWithPoint($.NSMakePoint(x, y)).getValueSize(point.mutableBytes, 16);
  const cgPointType = 1;
  const position = $.AXValueCreate(cgPointType, point.mutableBytes);
  return $.AXUIElementSetAttributeValue(windows[0].objectAtIndex(0), $("AXPosition"), position) === 0;
}
