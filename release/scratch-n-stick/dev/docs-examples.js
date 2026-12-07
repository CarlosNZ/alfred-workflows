#!/usr/bin/osascript -l JavaScript

// Swaps the notes in the notes folder for the screenshot notes in
// dev/docs-examples/, or in another folder laid out as it is (Checklister's
// screenshot notes), and back again:
//
//   dev/docs-examples.js install [folder]   put the notes aside and install the samples
//   dev/docs-examples.js uninstall          delete the samples and put the notes back
//
// install moves everything Finder shows in the notes folder (notes, and any
// images or folders beside them) into PUT_ASIDE, a subfolder, which the
// workflow doesn't list. The sidecars stay in .scratchnstick, so the sticky
// bundles and saved window frames, which are kept as long as a note's sidecar
// is, survive too (see "Sweeping sidecars" in dev/docs/storage.md). A daily
// sweep meanwhile dates those sidecars as if their notes were trashed, so
// uninstall within 30 days; the date is cleared when a note is next read.
//
// The samples get IDs and names as the workflow gives its own notes, dated
// AGES ago. The files in the folder's files/ (images the samples show) are
// copied beside them. The notes' IDs and the files' names are recorded in
// MANIFEST inside PUT_ASIDE, and only those notes are deleted by uninstall,
// with their sidecars, window bundles, states and saved frames, and only
// those files. Running install again resets the samples (to
// their text, look and dates) and leaves everything else as it is.
//
// Both stop if any sticky window is open, as a window saves its note (and
// its frame) as it closes: close them first (`sticky` › Close all). The notes
// folder is the one Alfred uses (`notes_folder` in prefs.plist, or notes/ in
// the workflow's data folder).

ObjC.import("Foundation");

const PUT_ASIDE = "Put aside for screenshots";
const MANIFEST = ".docs-examples.json";
const SIDECARS = ".scratchnstick"; // META_FOLDER in lib.js, which is private to it

// How long ago each sample was edited, by its number in its folder, so the
// list shows them in that order with each kind of edit time.
const AGES = ["30s", "20m", "2h", "5h", "1d", "2d", "4d", "6d", "14d", "35d", "60d"];
const SECONDS = { s: 1, m: 60, h: 3600, d: 86400 };

function run(argv) {
  loadLib(argv, "../scripts/lib.js");
  loadLib(argv, "../scripts/text-rules.js");
  loadLib(argv, "../scripts/note-files.js");
  loadLib(argv, "../scripts/note-saving.js");
  const command = argv[0];
  if (command !== "install" && command !== "uninstall") return "Usage: dev/docs-examples.js install [folder] | uninstall";
  const workflow = $(scriptFolder(argv)).stringByDeletingLastPathComponent.js;
  const source = argv[1] ? absolutePath(argv[1]) : `${workflow}/dev/docs-examples`;
  if (command === "install" && !$.NSFileManager.defaultManager.fileExistsAtPath(source)) {
    throw new Error(`No such folder: ${source}`);
  }
  const variable = variableOutsideAlfred(workflow);
  const store = noteStore(notesFolder(variable));
  const aside = `${store.folder}/${PUT_ASIDE}`;
  const manifestPath = `${aside}/${MANIFEST}`;

  const open = [...stickyNoteIds(variable)];
  if (open.length) {
    const titles = open.map((id) => store.read(id)?.title || id);
    throw new Error(`Close the sticky notes first (sticky › Close all): ${titles.join(", ")}`);
  }

  const lines = [`Notes folder: ${store.folder}`];
  const fm = $.NSFileManager.defaultManager;
  const hasAside = fm.fileExistsAtPath(aside);
  if (hasAside && !fm.fileExistsAtPath(manifestPath)) {
    throw new Error(`${aside} is there but wasn't made by this script; nothing changed`);
  }
  const manifest = hasAside ? JSON.parse(readText(manifestPath)) : null;

  // The manifest is written before anything moves, and with each sample
  // added, so a run that fails part way can still be undone with uninstall.
  const ids = [];
  const files = [];
  const writeManifest = () => writeFileAtomically(manifestPath, JSON.stringify({ ids, files }, null, 2) + "\n");

  if (command === "install") {
    if (manifest) {
      lines.push("Samples already installed: resetting them");
      removeSamples(store, manifest.ids, variable, lines);
      removeSampleFiles(store.folder, manifest.files, lines);
      writeManifest();
    } else {
      ensureFolder(aside, false);
      writeManifest();
      putNotesAside(store.folder, aside, lines);
    }
    const added = (id) => {
      ids.push(id);
      writeManifest();
    };
    installSamples(store, source, added, lines);
    const copied = (name) => {
      files.push(name);
      writeManifest();
    };
    installSampleFiles(store.folder, `${source}/files`, copied, lines);
  } else {
    if (!manifest) return lines.concat("No samples installed: nothing to do").join("\n");
    removeSamples(store, manifest.ids, variable, lines);
    removeSampleFiles(store.folder, manifest.files, lines);
    writeManifest();
    const made = folderNames(store.folder).filter((name) => !name.startsWith(".") && name !== PUT_ASIDE);
    if (putNotesBack(store.folder, aside, lines)) {
      removeFile(manifestPath);
      const ds = `${aside}/.DS_Store`;
      if (fm.fileExistsAtPath(ds)) removeFile(ds);
      if (folderNames(aside).length === 0) {
        removeFile(aside);
        lines.push(`Removed ${PUT_ASIDE}/`);
      }
    }
    if (made.length) {
      lines.push("Made since install and left in the notes folder:");
      for (const name of made) lines.push(`  ${name}`);
    }
  }
  return lines.join("\n");
}

// Moves every item Finder shows in the notes folder, except `aside`, into
// `aside`.
function putNotesAside(folder, aside, lines) {
  const name = $(aside).lastPathComponent.js;
  const names = folderNames(folder).filter((n) => !n.startsWith(".") && n !== name);
  for (const n of names) moveFileTo(`${folder}/${n}`, `${aside}/${n}`);
  lines.push(`Put ${names.length} items aside in ${name}/`);
}

// Moves everything Finder shows in `aside` back into the notes folder, never
// over an item of the same name, and returns whether `aside` is empty of them.
function putNotesBack(folder, aside, lines) {
  const names = folderNames(aside).filter((name) => !name.startsWith("."));
  const blocked = [];
  for (const name of names) {
    if ($.NSFileManager.defaultManager.fileExistsAtPath(`${folder}/${name}`)) blocked.push(name);
    else moveFileTo(`${aside}/${name}`, `${folder}/${name}`);
  }
  lines.push(`Put ${names.length - blocked.length} items back`);
  if (blocked.length) {
    lines.push(`Left in ${PUT_ASIDE}/, as the notes folder has items of the same name:`);
    for (const name of blocked) lines.push(`  ${name}`);
  }
  return blocked.length === 0;
}

// Writes each sample in `source` (docs-<n>-<name>.md, with its sidecar in
// .scratchnstick/) as a new note edited AGES[n - 1] ago, passing each one's ID
// to `added` as soon as its file is written.
function installSamples(store, source, added, lines) {
  const now = Date.now();
  const names = folderNames(source)
    .filter((name) => /^docs-\d+-.+\.md$/.test(name))
    .sort((a, b) => sampleNumber(a) - sampleNumber(b));
  for (const name of names) {
    const age = AGES[sampleNumber(name) - 1];
    if (!age) throw new Error(`No age for ${name} in AGES`);
    const date = new Date(now - Number(age.slice(0, -1)) * SECONDS[age.slice(-1)] * 1000);
    const text = readText(`${source}/${name}`);
    const sidecar = readText(`${source}/${SIDECARS}/${name.replace(/\.md$/, ".json")}`);
    const id = store.newId({ date });
    const path = `${store.folder}/${noteFileName(id, text)}`;
    writeFileAtomically(path, text);
    added(id);
    setFileDates(path, date);
    store.updateMeta(id, Object.assign(sidecar ? JSON.parse(sidecar) : {}, { created: formatLocalIsoDate(date) }));
    lines.push(`added   ${id}  ${noteSummary(text).title}`);
  }
}

// Copies each file in `source` into the notes folder, passing its name to
// `copied` once it's there.
function installSampleFiles(folder, source, copied, lines) {
  for (const name of folderNames(source).filter((n) => !n.startsWith("."))) {
    copyFileTo(`${source}/${name}`, `${folder}/${name}`);
    copied(name);
    lines.push(`copied  ${name}`);
  }
}

function removeSampleFiles(folder, names, lines) {
  for (const name of names) {
    if ($.NSFileManager.defaultManager.fileExistsAtPath(`${folder}/${name}`)) removeFile(`${folder}/${name}`);
    lines.push(`deleted ${name}`);
  }
}

function sampleNumber(name) {
  return Number(/^docs-(\d+)-/.exec(name)[1]);
}

// Deletes the samples with `ids`: the note (whatever its text now), its
// sidecar, window bundles and state, and its sticky window's saved frame.
function removeSamples(store, ids, variable, lines) {
  const fm = $.NSFileManager.defaultManager;
  const defaults = alfredUiDefaults();
  const frameKeys = new Set(defaults.keys());
  for (const id of ids) {
    const title = store.read(id)?.title;
    if (store.exists(id)) removeFile(store.notePath(id));
    const sidecar = `${store.folder}/${SIDECARS}/${id}.json`;
    if (fm.fileExistsAtPath(sidecar)) removeFile(sidecar);
    const frameKey = stickyWindowFrameKey(noteBundlePath(id, "sticky", variable));
    removeNoteBundle(id, null, variable);
    removeNoteState(id, variable);
    if (frameKeys.has(frameKey)) defaults.remove(frameKey);
    lines.push(`deleted ${id}  ${title || "(note already gone)"}`);
  }
}

// Reads a workflow variable as Alfred would set it: from the environment when
// Alfred runs this, otherwise from the User Configuration saved in prefs.plist,
// with the data and cache folders worked out from the bundle ID.
function variableOutsideAlfred(workflow) {
  const prefs = $.NSDictionary.dictionaryWithContentsOfFile(`${workflow}/prefs.plist`);
  const bundleId = $.NSDictionary.dictionaryWithContentsOfFile(`${workflow}/info.plist`).objectForKey("bundleid").js;
  const home = $.NSHomeDirectory().js;
  const fallback = {
    alfred_workflow_data: `${home}/Library/Application Support/Alfred/Workflow Data/${bundleId}`,
    alfred_workflow_cache: `${home}/Library/Caches/com.runningwithcrayons.Alfred/Workflow Data/${bundleId}`,
  };
  return (name) => {
    const fromEnvironment = workflowVariable(name);
    if (fromEnvironment) return fromEnvironment;
    const saved = prefs.isNil() ? $() : prefs.objectForKey(name);
    return !saved.isNil() && saved.js ? saved.js : fallback[name] || "";
  };
}

function absolutePath(path) {
  if (!path.startsWith("/")) path = `${$.NSFileManager.defaultManager.currentDirectoryPath.js}/${path}`;
  return $(path).stringByStandardizingPath.js;
}

function scriptFolder(argv) {
  const args = ObjC.deepUnwrap($.NSProcessInfo.processInfo.arguments);
  let script = args[args.length - argv.length - 1];
  if (!script.startsWith("/")) script = `${$.NSFileManager.defaultManager.currentDirectoryPath.js}/${script}`;
  return $(script).stringByDeletingLastPathComponent.stringByStandardizingPath.js;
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
