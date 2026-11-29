#!/bin/zsh
# Tests lib.js's storage functions (dev/test-storage.js does the work) against
# a temporary folder from mktemp, deleted afterwards. Never touches the real
# notes folder or the workflow folder. Run from anywhere:
#
#   dev/test-storage.sh             everything
#   SKIP_TRASH=1 dev/test-storage.sh   without the Trash test
#
# The Trash test moves one note it created to the Trash through Finder (macOS
# asks for permission to control Finder the first time), then deletes just
# that file from the Trash.

setopt err_return pipe_fail no_unset
here=${0:A:h}
workflow=${here:h}
runner=$here/test-storage.js
tmp=$(mktemp -d "${${TMPDIR:-/tmp}%/}/scratchnstick-test.XXXXXX")
cleanup() {
  [[ $tmp == */scratchnstick-test.* ]] && chmod -R u+w "$tmp" && rm -rf -- "$tmp"
}
trap cleanup EXIT
failures=0

ok() { print -r -- "ok    $1" }
fail() { print -r -- "FAIL  $1"; (( failures++ )) || true }

print "# Loading lib.js (run from other folders, as Alfred runs external scripts)"
expected="loaded $workflow/scripts/lib.js"
ln -s "$workflow" "$tmp/linked"
check_loader() {
  local label=$1 dir=$2 script=$3 out
  out=$(cd "$dir" && "$script" loader 2>&1) || true
  # Through the symlink, lib.js is found at the symlinked path.
  if [[ $out == "$expected"* || $out == "loaded $tmp/linked/scripts/lib.js"* ]]; then ok "$label"; else fail "$label: $out"; fi
}
check_loader "absolute path, from the temp folder" "$tmp" "$runner"
check_loader "absolute path, from /" / "$runner"
check_loader "relative path, from the folder above the workflow" "${workflow:h}" "./${workflow:t}/dev/test-storage.js"
check_loader "relative path, from inside dev/" "$here" "./test-storage.js"
check_loader "through a symlinked workflow folder (as Alfred links it)" "$tmp" "linked/dev/test-storage.js"
out=$(cd "$tmp" && osascript -l JavaScript "$runner" loader 2>&1) || true
if [[ $out == "$expected"* ]]; then ok "run with osascript -l JavaScript <path>"; else fail "osascript <path>: $out"; fi

"$runner" test "$tmp/unit" || (( failures++ )) || true

print "\n# Concurrent saves (separate processes racing on one note)"
# The long versions are about 5 MB, so that writes take long enough to overlap
# despite osascript's startup time: at this size a plain write in place leaves
# a mixed note every time (tested), while the atomic save never does.
conc=$tmp/concurrent
mkdir -p "$conc/notes"
for round in create overwrite; do
  for i in {1..12}; do
    if (( i % 2 )); then
      { for j in {1..200000}; do print "long version $i, line $j"; done } > "$conc/text-$i"
    else
      print "short version $i" > "$conc/text-$i"
    fi
  done
  pids=()
  for i in {1..12}; do "$runner" save "$conc/notes" race "$conc/text-$i" "$conc/save.lock" > /dev/null & pids+=($!); done
  wait $pids
  matched=0
  for i in {1..12}; do cmp -s "$conc/notes/race.md" "$conc/text-$i" && matched=1; done
  if (( matched )); then ok "$round: the note is exactly one complete version"; else fail "$round: the note matches no version"; fi
  leftovers=$(ls -A "$conc/notes" "$conc/notes/.scratchnstick" | grep -c '^\.scratchnstick-save-' || true)
  if (( leftovers == 0 )); then ok "$round: no temporary files left"; else fail "$round: $leftovers temporary files left"; fi
done

# A note named for its title, with each version's title different, so most
# saves rename it: with the save lock, there's only ever one file for it.
id=20261120-153012
for round in create overwrite; do
  for i in {1..12}; do
    { print "# Version $i"; if (( i % 2 )); then for j in {1..200000}; do print "line $j"; done; fi } > "$conc/titled-$i"
  done
  pids=()
  for i in {1..12}; do "$runner" save "$conc/notes" $id "$conc/titled-$i" "$conc/save.lock" > /dev/null & pids+=($!); done
  wait $pids
  files=("$conc/notes/$id"(|\ *).md(N))
  if (( ${#files} == 1 )); then ok "titled, $round: one file for the note"; else fail "titled, $round: ${#files} files for the note: ${files:t}"; fi
  matched=0
  for i in {1..12}; do [[ ${files[1]:t} == "$id Version $i.md" ]] && cmp -s "${files[1]}" "$conc/titled-$i" && matched=1; done
  if (( matched )); then ok "titled, $round: exactly one complete version, named for its title"; else fail "titled, $round: ${files[1]:t} matches no version"; fi
  leftovers=$(ls -A "$conc/notes" "$conc/notes/.scratchnstick" | grep -c '^\.scratchnstick-save-' || true)
  if (( leftovers == 0 )); then ok "titled, $round: no temporary files left"; else fail "titled, $round: $leftovers temporary files left"; fi
done

print "\n# A change of notes folder, noticed by list.js"
mv=$tmp/change
mkdir -p "$mv/data/notes/.scratchnstick" "$mv/cache" "$mv/new"
print -rn "Left behind" > "$mv/data/notes/a.md"
print -rn '{"colour":3}' > "$mv/data/notes/.scratchnstick/moved.json"
print -rn "Moved by hand" > "$mv/new/moved.md"
# The example notes count as added, so list.js lists only these notes.
print -r -- "{\"lastNotesFolder\": \"$mv/data/notes\", \"examplesInstalled\": \"2026-01-01T00:00:00+13:00\"}" > "$mv/data/state.json"
record() { plutil -extract lastNotesFolder raw -o - "$mv/data/state.json" }
expect() { if [[ $2 == "$3" ]]; then ok "$1"; else fail "$1: got '$2', expected '$3'"; fi }
listjs() { (cd "$tmp" && env alfred_workflow_data=$mv/data alfred_workflow_cache=$mv/cache notes_folder=$1 "$workflow/scripts/list.js" "${2:-}" ${3:-}) }
titles() { grep -o '"title":"[^"]*"' | tr '\n' ' ' }
leftover='"title":"Your earlier notes are still in the workflow'"'"'s own folder"'
expect "list.js after a change of folder: the new folder's notes, after where the earlier ones are" "$(listjs "$mv/new" | titles)" "$leftover \"title\":\"New note\" \"title\":\"Moved by hand\" "
expect "…the record is the new folder, and the notes left behind stay" "$(record) $(cat "$mv/data/notes/a.md")" "$mv/new Left behind"
expect "…the sidecars went along, so a note moved by hand has its colour" "$([[ -e $mv/data/notes/.scratchnstick ]] && print left || print gone) $(plutil -extract colour raw -o - "$mv/new/.scratchnstick/moved.json")" "gone 3"
expect "…↩ on the first result sets show_old_notes, with no arg" "$(listjs "$mv/new" | grep -o '"arg":"","variables":{"show_old_notes":"1"}')" '"arg":"","variables":{"show_old_notes":"1"}'
expect "the sticky notes list has it too" "$(listjs "$mv/new" "" stickies | titles)" "$leftover "
expect "with a query: not shown" "$(listjs "$mv/new" moved | titles)" '"title":"Moved by hand" '
expect "…it sweeps the sidecars, recording the day in the state, which keeps the record" "$(plutil -extract lastSidecarSweep raw -o - "$mv/data/state.json" | cut -c1-10) $(record)" "$(date +%F) $mv/new"
expect "a missing notes folder: Missing notes folder" "$(listjs "$mv/missing" | grep -o '"title":"[^"]*","subtitle":"[^"]*"')" "\"title\":\"Missing notes folder\",\"subtitle\":\"$mv/missing\""
expect "…and the record stays" "$(record)" "$mv/new"
rm "$mv/data/notes/a.md"
expect "nothing left in the default folder: not shown" "$(listjs "$mv/new" | titles)" '"title":"New note" "title":"Moved by hand" '

if [[ -n ${SKIP_TRASH:-} ]]; then
  print "\n# Trash: skipped (SKIP_TRASH)"
else
  "$runner" trash "$tmp/trash" || (( failures++ )) || true
fi

print
if (( failures )); then print "FAILED: $failures failing step(s)"; exit 1; else print "All passed"; fi
