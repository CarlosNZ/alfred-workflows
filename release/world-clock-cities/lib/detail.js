// The city detail view, in two versions: the inline view, inside Alfred, on
// ↩, and the detail window, a window of its own, on ⌘↩. Loaded by results.js,
// which builds each listed city's inline view (inlinePackages) and hands the
// city to a detail window through workflow variables, and by detail.js, the
// view's pulse script, which fills it in. Its layout is in lib/panel.js. Uses
// format.js, pictures.js and panel.js.

// The fields of a Clock city record that describeCity reads.
const DETAIL_CITY_FIELDS = [
  "identifier",
  "name",
  "countryName",
  "localeCode",
  "displayNameIncludingCountryUsesOnlyCountry",
  "timeZone",
  "latitude",
  "longitude",
];

// How soon the next clock change must be for the view to tell of it, when it
// shows now.
const DETAIL_CLOCK_CHANGE_DAYS = 7;

// Workflow variables set on a city's result, for the detail view:
// detail_slug names the city (citySlug, from Clock's identifier);
// detail_title is the detail window's title; detail_clock_change is "1" when the
// view has a line for a clock change (detailClockChange), "0" otherwise.
// panel.zsh and inlinePackages use these to pick the city's package and its
// layout. detail_city is the city's record, as JSON, which they save in the
// package for the pulse script: the Clock record and isLocal. Handing over
// the record spares the pulse reading Clock's list every second, which also
// needs Full Disk Access that the view's own process may not have.
// detail_picture_city is the city's record for the picture fetcher
// (pictureFetchRecord), which is started for this city alone when its view
// opens without its picture. The detail window's key adds detail_launch (see
// clockCityItem in results.js). The mode and typed time aren't in the record:
// every view follows the results' latest (see saveShownTime). `typed` is the
// typed time (readTypedTime), or null for now.
function detailVariables(city, info, typed, now) {
  const record = Object.fromEntries(DETAIL_CITY_FIELDS.filter((key) => city[key] != null).map((key) => [key, city[key]]));
  return {
    detail_slug: citySlug(city),
    detail_title: info.name,
    detail_clock_change: detailClockChange(info, typed, now) ? "1" : "0",
    detail_city: JSON.stringify({ city: record, isLocal: info.isLocal }),
    detail_picture_city: JSON.stringify(pictureFetchRecord(city)),
  };
}

// The inline views' packages, for results.js, which gives each listed city's
// as its result's arg: ↩ opens it with nothing in between, so it has to be
// there before the results are shown (see "Detail views" in DEVELOPMENT.md).
// `workflowDir` is the workflow folder and `windowKey` the key that opens a
// detail window from the results, which the layout binds (see panelShortcuts
// in lib/panel.js).
//
//   packageFor(variables)  the path of the package for the city with these
//                          detailVariables, written if it's missing or out of
//                          date; "" if it can't be written, logging why, so
//                          the views never stop the results
//   save()                 records what was written
//
// A package is panels/<slug>-<variant>.alfredui in the cache: a link to the
// variant's layout, a link to detail.js (the pulse script), the city's record
// in city.json, and its record for the picture fetcher in picture-city.json.
// The variant is in its name, so a view that's open keeps its layout when the
// city's variant changes under it (its picture turning out not to exist,
// say): the pulse reads the layout the view opened with. The layouts are in
// panels/layouts/, built when missing (see updatePanelCache for when they're
// cleared).
//
// The list reruns every second, so a run writes nothing when nothing has
// changed: panels/inline-packages.json holds what each package was written
// from, and the folders are read once.
function inlinePackages(workflowDir, windowKey) {
  const fm = $.NSFileManager.defaultManager;
  const panelsDir = `${workflowCacheDir()}/panels`;
  const indexPath = `${panelsDir}/inline-packages.json`;
  const layouts = {};
  let index, existing, hasSlot;
  let changed = false;

  function writeFile(path, text) {
    const error = $();
    if (!$(text).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, error)) {
      throw new Error(`Can't write ${path}: ${error.localizedDescription.js}`);
    }
  }

  function makeFolder(path) {
    const error = $();
    if (!fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(path, true, $(), error)) {
      throw new Error(`Can't make ${path}: ${error.localizedDescription.js}`);
    }
  }

  function link(path, target) {
    fm.removeItemAtPathError(path, null);
    const error = $();
    if (!fm.createSymbolicLinkAtPathWithDestinationPathError(path, target, error)) {
      throw new Error(`Can't link ${path}: ${error.localizedDescription.js}`);
    }
  }

  function readState() {
    if (index) return;
    const text = $.NSString.stringWithContentsOfFileEncodingError(indexPath, $.NSUTF8StringEncoding, null);
    try {
      index = (text.isNil() ? null : JSON.parse(text.js)) || {};
    } catch (error) {
      index = {};
    }
    existing = new Set(directoryNames(panelsDir));
    // Packages deleted by updatePanelCache leave the index too.
    for (const name of Object.keys(index)) {
      if (!existing.has(name)) {
        delete index[name];
        changed = true;
      }
    }
    hasSlot = pictureSlots(picturesDir());
  }

  // The variant's name and its layout's path, with the layout built if needed.
  function layoutFor(picture, clockChange) {
    const variant = `inline-${picture ? 1 : 0}-${clockChange ? 1 : 0}-${windowKey || "nokey"}`;
    if (layouts[variant]) return layouts[variant];
    const path = `${panelsDir}/layouts/${variant}.json`;
    if (!fm.fileExistsAtPath(path)) {
      // The layout measures its text with AppKit, and only this needs
      // lib/panel.js, so neither is loaded on a run that builds nothing.
      ObjC.import("AppKit");
      if (typeof panelUi !== "function") loadLib("lib/panel.js");
      makeFolder(`${panelsDir}/layouts`);
      const ui = panelUi({ launch: "inline", picture, clockChange, windowPrefs: false, windowKey });
      writeFile(path, JSON.stringify(ui, null, 2));
    }
    return (layouts[variant] = { variant, path });
  }

  function packageFor(variables) {
    try {
      readState();
      const layout = layoutFor(hasSlot(variables.detail_slug), variables.detail_clock_change === "1");
      const name = `${variables.detail_slug}-${layout.variant}.alfredui`;
      const path = `${panelsDir}/${name}`;
      const contents = [layout.path, workflowDir, variables.detail_city, variables.detail_picture_city].join("\n");
      if (index[name] === contents && existing.has(name)) return path;
      makeFolder(path);
      link(`${path}/ui.json`, layout.path);
      link(`${path}/detail.js`, `${workflowDir}/detail.js`);
      writeFile(`${path}/city.json`, variables.detail_city);
      writeFile(`${path}/picture-city.json`, variables.detail_picture_city);
      index[name] = contents;
      existing.add(name);
      changed = true;
      return path;
    } catch (error) {
      console.log(`Inline view: ${error}`);
      return "";
    }
  }

  function save() {
    if (!changed) return;
    try {
      writeFile(indexPath, JSON.stringify(index));
    } catch (error) {
      console.log(`Inline view: ${error}`);
    }
  }

  return { packageFor, save };
}

// Clears out the detail views' cache, panels/, for results.js to call on every
// run with Clock's whole list. After an upgrade, when alfred_workflow_version
// differs from the one recorded in panels/version, everything but the shown
// time is deleted, so the layouts are rebuilt from the new lib/panel.js; this
// waits while a detail window is open, as its pulse sizes the window from its
// layout. Otherwise the packages of cities no longer in Clock are deleted,
// except an open detail window's. Without the version (run outside Alfred),
// only the second applies. Errors are logged, so this never stops the results.
function updatePanelCache(cities) {
  try {
    const fm = $.NSFileManager.defaultManager;
    const dir = `${workflowCacheDir()}/panels`;
    const versionPath = `${dir}/version`;
    const version = environmentValue("alfred_workflow_version");
    const recorded = $.NSString.stringWithContentsOfFileEncodingError(versionPath, $.NSUTF8StringEncoding, null);

    if (version && (recorded.isNil() || recorded.js !== version)) {
      if (isProcessRunning(`${dir}/.*-window\\.alfredui`)) return;
      for (const name of directoryNames(dir)) {
        if (name !== "shown-time.json") fm.removeItemAtPathError(`${dir}/${name}`, null);
      }
      fm.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(dir, true, $(), null);
      $(version).writeToFileAtomicallyEncodingError(versionPath, true, $.NSUTF8StringEncoding, null);
      return;
    }

    const slugs = new Set(cities.map(citySlug));
    for (const name of directoryNames(dir)) {
      const match = name.match(/^(.+)-(inline-[^.]+|window)\.alfredui$/);
      if (!match || slugs.has(match[1])) continue;
      const path = `${dir}/${name}`;
      if (match[2] === "window" && isProcessRunning(path)) continue;
      fm.removeItemAtPathError(path, null);
    }
  } catch (error) {
    console.log(`Detail views' cache: ${error}`);
  }
}

// Whether a process's command line matches the pattern (an extended regular
// expression), as pgrep -f reads it.
function isProcessRunning(pattern) {
  const task = $.NSTask.alloc.init;
  task.launchPath = "/usr/bin/pgrep";
  task.arguments = $(["-qf", "--", pattern]);
  task.standardOutput = $.NSFileHandle.fileHandleWithNullDevice;
  task.standardError = $.NSFileHandle.fileHandleWithNullDevice;
  task.launch;
  task.waitUntilExit;
  return task.terminationStatus === 0;
}

// The User Configuration variables the detail views' text depends on, saved
// for the pulse with the time the results show (saveShownTime): the time
// format, and the working day behind meeting mode's working status.
const VIEW_SETTINGS = ["time_format", "work_start", "work_end"];

// Where results.js saves the time its results show, for the detail views:
// panels/shown-time.json in the cache, next to the views' packages.
function shownTimePath() {
  return `${workflowCacheDir()}/panels/shown-time.json`;
}

// Saves the time the results show, and their mode, so every open detail view
// shows the same: typed is null for now, or the typed time (see
// savedTypedTime); meeting is true in meeting mode and false in clock mode.
// Meeting mode now has a typed time (a relative one of 0 minutes), and clock
// mode can be at a typed time (see readModeSwitch). Saved with the values of the
// User Configuration variables the views use (VIEW_SETTINGS) as settings. When the testing variables are set,
// it also saves testNow, WCC_NOW's value, and testTimeZone, the Mac's
// zone as TZ made it. They're saved because the views' pulse runs in Alfred's
// UI helper, which doesn't get the workflow's variables. results.js calls it whenever a query gives a moment, not
// while a typed time is incomplete or unreadable, so views keep the last
// time until the query gives another. Only written when it changes, since the
// list reruns every second; written to a temporary file and moved into
// place, so a pulse never reads half a file. Errors are logged rather than
// thrown: the views never stop the results.
function saveShownTime(typed, meeting, now) {
  try {
    const text = JSON.stringify({
      typed: typed ? savedTypedTime(typed, now) : null,
      meeting,
      settings: Object.fromEntries(VIEW_SETTINGS.map((name) => [name, environmentValue(name)])),
      testNow: environmentValue("WCC_NOW") || undefined,
      testTimeZone: environmentValue("TZ") ? macTimeZone() : undefined,
    });
    const path = shownTimePath();
    const current = $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null);
    if (!current.isNil() && current.js === text) return;
    $.NSFileManager.defaultManager.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(
      $(path).stringByDeletingLastPathComponent,
      true,
      $(), // nil: no attributes
      null,
    );
    $(text).writeToFileAtomicallyEncodingError(path, true, $.NSUTF8StringEncoding, null);
  } catch (error) {
    console.log(`Shown time: ${error}`);
  }
}

// What the views keep of a typed time (from readTypedTime): its kind, the
// zone it was read in and the city that set it, and the moment as an ISO
// string, or for a relative time the minutes from now instead, so the view
// keeps it relative to the clock (detailMoment) and it stays the same from
// one run of the results to the next.
function savedTypedTime(typed, now) {
  return {
    kind: typed.kind,
    timeZone: typed.timeZone,
    anchor: typed.anchor,
    anchorCountry: typed.anchorCountry,
    ...(typed.kind === "relative"
      ? { minutes: Math.round((typed.moment - now) / 60000) }
      : { moment: typed.moment.toISOString() }),
  };
}

// The moment the view shows: now, or the typed time, which for a relative
// time moves with the clock.
function detailMoment(typed, now) {
  if (!typed) return now;
  if (typed.kind === "relative") return new Date(now.getTime() + typed.minutes * 60000);
  return new Date(typed.moment);
}

// The clock change the view tells of, as { date, shiftMinutes }, or null.
// Showing now, the next one if it's within DETAIL_CLOCK_CHANGE_DAYS. At a
// typed time (`typed`, in either mode), the one between now and then, however
// far, as in the results: it's why the time there differs from what today's
// offset suggests.
function detailClockChange(info, typed, now) {
  if (typed) return info.clockChangeFromNow;
  const change = info.nextClockChange;
  return change && change.date - now <= DETAIL_CLOCK_CHANGE_DAYS * 86400000 ? change : null;
}

// The pulse's output for a city: a JSON update of the view's components, by
// id (see lib/panel.js). `typed` is the saved typed time (see
// savedTypedTime), or null for now; `meeting` is true in meeting mode; `picture` is the city's picture state (pictureState),
// with `details`, its <slug>.json (pictureDetails), when it's shown;
// `iconsDir` holds the tiles' icons and the sunrise and sunset symbols; `layout` says whether the view has a
// picture slot ({ picture }), which sets how wide the city's text can be.
// Ids the view's layout doesn't have (the clock change line, say) are
// ignored by Alfred. The labels that can be too long get a font that fits
// their text (fittedFont), sent every time, since the text can change.
//
// The two modes fill the same components, so a detail window can switch
// between them: the tile is the phase of the day or the working status; and
// the sun details are the sun's elevation and the day length, or the working
// day and the nearest sunrise or sunset (left out in polar day or night, which
// the sun times line already names). The context line follows the moment
// rather than the mode: the offset from you for now, or the typed time, which
// says the view isn't showing now.
function detailUpdate(info, { typed, meeting, now, picture, iconsDir, layout }) {
  const change = detailClockChange(info, typed, now);
  const tile = meeting ? `status-${info.workingStatus}` : info.dayPhase && `phase-${info.dayPhase}`;
  const details = meeting
    ? [formatWorkingDaySentence(info.workingDayTiming), info.polar ? "" : formatNearestSunEvent(info)]
    : [formatSunElevation(info), formatDayLengthLine(info)];
  const sunEvents = Boolean(!info.polar && info.sunrise && info.sunset);
  const ids = {
    context: { text: typed ? formatTypedReference(typed, info.moment) : formatOffsetFromYou(info) },
    city: { text: info.name },
    country: { text: formatCountry(info) || " " },
    time: { text: formatTime(info.moment, info.timeZone) },
    date: { text: formatLongDate(info.moment, info.timeZone) },
    flag: { text: flagEmoji(info.countryCode) || " " },
    zone: { text: formatZoneLine(info) },
    clockchange: { text: change ? formatClockChangeSentence(change, now, info.timeZone) : " " },
    tile: tile ? { image: { type: "file", src: `${iconsDir}/${tile}.png` }, hidden: false } : { hidden: true },
    sunevents: { hidden: !sunEvents },
    sunrisesymbol: { image: { type: "file", src: `${iconsDir}/symbol-sunrise.png` } },
    sunsetsymbol: { image: { type: "file", src: `${iconsDir}/symbol-sunset.png` } },
    sunrisetime: { text: sunEvents ? formatTime(info.sunrise, info.timeZone) : " " },
    sunsettime: { text: sunEvents ? formatTime(info.sunset, info.timeZone) : " " },
    sunpolar: { text: formatPolar(info) || " " },
    sundetail1: { text: details[0] || " " },
    sundetail2: { text: details[1] || " " },
    picture: picture.state === "shown" ? { image: { type: "file", src: picture.path }, hidden: false } : { hidden: true },
    pictureloading: { hidden: picture.state !== "loading" },
    picturelink: pictureLinkUpdate(picture),
  };
  for (const id of ["city", "country", "date", "context", "zone"]) ids[id].font = fittedFont(id, ids[id].text, layout);
  return { update: { ids } };
}

// The button over the picture (see pictureSlot in lib/panel.js): shown with a
// picture that has a page to open, with its credit as the tooltip and the
// accessibility label.
function pictureLinkUpdate(picture) {
  const credit = picture.state === "shown" && pictureClick(picture.details) && formatPictureCredit(picture.details);
  if (!credit) return { hidden: true };
  return { hidden: false, tooltip: credit, accessibility: { label: credit.replace(/\n/g, ". ") } };
}
