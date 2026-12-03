#!/bin/zsh -f
# Checks parseChecklist against the fixtures: each dev/fixtures/<name>.md
# beside <name>.model.json, the items expected, one per line. With -u, writes
# the items as they are into the .model.json files instead, so a change shows
# in git diff.

emulate -L zsh
here=${0:A:h}
workflow=${here:h}
fixtures=$here/fixtures
update=0
[[ ${1-} == -u ]] && update=1
out=$(mktemp -d)
trap "rm -rf ${(q)out}" EXIT

osascript -l JavaScript -e '
  ObjC.import("Foundation");
  const read = (path) => $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null).js;
  function run(argv) {
    const [workflow, out, ...notes] = argv;
    for (const file of ["vendor/markdown-it/markdown-it.umd.min.js", "scripts/note-tasks.js", "scripts/model.js"])
      (0, eval)(read(`${workflow}/${file}`));
    const md = noteTaskParser(markdownit);
    for (const note of notes) {
      const items = parseChecklist(read(note), md);
      const json = items.length ? `[\n${items.map((item) => JSON.stringify(item)).join(",\n")}\n]\n` : "[]\n";
      const name = note.split("/").pop().replace(/\.md$/, ".model.json");
      $(json).writeToFileAtomicallyEncodingError(`${out}/${name}`, true, $.NSUTF8StringEncoding, null);
    }
  }' $workflow $out $fixtures/*.md || exit 1

failures=0
for got in $out/*.model.json; do
  expected=$fixtures/${got:t}
  if (( update )); then
    cmp -s $got $expected || { cp $got $expected; print -r -- "wrote ${expected:t}" }
  elif cmp -s $got $expected; then
    print -r -- "ok    ${got:t:r:r}"
  else
    print -r -- "FAIL  ${got:t:r:r}"
    diff -u --label expected --label got $expected $got 2>&1 | sed 's/^/      /'
    (( failures++ ))
  fi
done

(( update )) && exit 0
print
if (( failures )); then print "FAILED: $failures"; exit 1; else print "All passed"; fi
