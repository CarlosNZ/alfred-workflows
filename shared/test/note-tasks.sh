#!/bin/zsh -f
# Tests note-tasks.js: which list items the task rule gives a box, on which
# line, toggleNoteTask agreeing with it, and the parser's options. Run in JXA
# with the shared markdown-it.

emulate -L zsh
repo=${0:A:h:h:h}
script=$repo/shared/scripts/note-tasks.js
markdownit=$repo/shared/scripts/markdown-it.umd.min.js
failures=0

expect() {
  if [[ $2 == "$3" ]]; then
    print -r -- "ok    $1"
  else
    print -r -- "FAIL  $1"$'\n'"      got:      $2"$'\n'"      expected: $3"
    (( failures++ ))
  fi
}

# Evaluates the JavaScript expression $1 with markdown-it and note-tasks.js
# loaded, `text` being $2.
tasks() {
  osascript -l JavaScript -e '
    ObjC.import("Foundation");
    const read = (path) => $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null).js;
    function run(argv) {
      (0, eval)(read(argv[0]));
      (0, eval)(read(argv[1]));
      const text = argv[3];
      // Each box: its line, x or o, and ! if toggleNoteTask would refuse its tick.
      const boxes = () =>
        [...noteTaskParser(markdownit).render(text).matchAll(/<input type="checkbox" data-line="(\d+)"( checked)?>/g)]
          .map(([, line, checked]) => `${line}${checked ? "x" : "o"}${toggleNoteTask(text, Number(line), !checked) === null ? "!" : ""}`)
          .join(" ");
      return String(new Function("text", "boxes", `return ${argv[2]}`)(text, boxes));
    }' "$markdownit" "$script" "$@"
}

sample=$'---\ntitle: x\n---\n# Tasks\n\n- [ ] one\n- [x] two\n  - [X] nested\n\n1. [ ] numbered\n2) [x] **bold** start\n\n> - [ ] quoted\n>   - [x] quoted nested\n\n- [ ]\n- [x]no space\n- not [ ] a task\n\n[ ] not in a list\n\n* [ ] lazy\ncontinued\n\n```\n- [ ] in a code fence\n```\n\n    - [ ] indented code\n'
expect "rule: a box per task, on its source line; toggleNoteTask agrees" "$(tasks 'boxes()' $sample)" "5o 6x 7x 9o 10x 12o 13x 21o"
expect "rule: the box replaces the brackets" "$(tasks 'noteTaskParser(markdownit).render(text).replace(/\n/g, "")' $'- [ ] one\n- [x] two')" '<ul><li class="task"><input type="checkbox" data-line="0">one</li><li class="task done"><input type="checkbox" data-line="1" checked>two</li></ul>'
expect "rule: the list item records each task, as the page shows it" "$(tasks 'noteTaskParser(markdownit).parse(text, {}).filter((t) => t.type === "list_item_open").map((t) => JSON.stringify(t.meta && t.meta.task)).join(" ") + " | " + boxes()' $'- [ ] one\n  - not a task\n- [X] two')" '{"done":false,"line":0} null {"done":true,"line":2} | 0o 2x'
expect "parser: raw HTML is escaped, so it starts no block" "$(tasks 'boxes() + " | " + noteTaskParser(markdownit).render(text).replace(/\n/g, "")' $'<div>\n- [ ] after a tag\n\n</div>')" '1o | <p>&lt;div&gt;</p><ul><li class="task"><input type="checkbox" data-line="1">after a tag</li></ul><p>&lt;/div&gt;</p>'

expect "toggle: ticks a box" "$(tasks 'JSON.stringify(toggleNoteTask(text, 1, true))' $'# A\n  - [ ] one\n- [ ] two')" '"# A\n  - [x] one\n- [ ] two"'
expect "toggle: unticks [X], keeping the rest of the line" "$(tasks 'JSON.stringify(toggleNoteTask(text, 0, false))' $'> 3. [X]\tthree [x]')" '"> 3. [ ]\tthree [x]"'
expect "toggle: refuses a box already in that state, a line that isn't one, and a line out of range" "$(tasks '[toggleNoteTask(text, 0, false), toggleNoteTask(text, 1, true), toggleNoteTask(text, 2, true), toggleNoteTask(text, -1, true), toggleNoteTask(text, 0.5, true)].join(",")' $'- [ ] one\nnot a task')" ",,,,"
expect "line: the groups around the mark" "$(tasks 'JSON.stringify(noteTaskLine().exec(text).slice(1))' $'  * [x] item')" '["  * [","x","] "]'

print
if (( failures )); then print "FAILED: $failures"; exit 1; else print "All passed"; fi
