#!/bin/zsh
# Tests scripts/open.js, scripts/window.js and scripts/changed.sh, the note
# window's scripts, and the page's task rule, by running them as Alfred does
# (with the workflow's variables set) against a temporary notes folder and
# cache folder from mktemp, deleted afterwards. No windows are opened. Run
# from anywhere: dev/test-window.sh

setopt err_return pipe_fail no_unset
here=${0:A:h}
workflow=${here:h}
scripts=$workflow/scripts
tmp=$(mktemp -d "${${TMPDIR:-/tmp}%/}/scratchnstick-test.XXXXXX")
trap '[[ $tmp == */scratchnstick-test.* ]] && rm -rf -- "$tmp"' EXIT
notes=$tmp/notes
cache=$tmp/cache
mkdir -p "$notes" "$cache"
failures=0
wj=$'⁠'

expect() {
  local label=$1 actual=$2 expected=$3
  # The expected text is a pattern (* matches anything), with | taken literally.
  if [[ $actual == ${~${expected//|/\\|}} ]]; then print -r -- "ok    $label"; else print -r -- "FAIL  $label"$'\n'"      got:      ${actual//$'\n'/$'\n'                }"$'\n'"      expected: $expected"; (( failures++ )) || true; fi
}

# As expect, but the expected text is taken literally, with no patterns.
expect_exact() {
  local label=$1 actual=$2 expected=$3
  if [[ $actual == "$expected" ]]; then print -r -- "ok    $label"; else print -r -- "FAIL  $label"$'\n'"      got:      ${actual//$'\n'/$'\n'                }"$'\n'"      expected: $expected"; (( failures++ )) || true; fi
}

# Runs open.js with the workflow's variables (extra ones as NAME=value before
# the arguments) and prints its arg.
open_note() {
  local -a vars=()
  while [[ ${1:-} == *=* ]]; do vars+=$1; shift; done
  env notes_folder=$notes alfred_workflow_data=$notes.data alfred_workflow_cache=$cache "${vars[@]}" "$scripts/open.js" "$@" | json - 'd.alfredworkflow.arg'
}

# Runs window.js or changed.sh as a window's action does (only the alfred_*
# variables).
window_js() { env alfred_workflow_cache=$cache "$scripts/window.js" "$@" }
changed() { env alfred_workflow_cache=$cache "$scripts/changed.sh" "$@" }

# The file of the note with this ID: a note named by its creation time is
# renamed to follow its title.
note_file() {
  local files=($notes/$1.md(N) $notes/"$1 "*.md(N))
  print -r -- ${files[1]:-$notes/$1.md}
}

# Evaluates a JavaScript expression with `d` the JSON in a file (- for stdin).
json() {
  osascript -l JavaScript -e '
    ObjC.import("Foundation");
    function run(argv) {
      const data = argv[0] === "-" ? $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile : $.NSData.dataWithContentsOfFile(argv[0]);
      const d = JSON.parse($.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding).js);
      const value = new Function("d", `return (${argv[1]});`)(d);
      return typeof value === "string" ? value : JSON.stringify(value);
    }' "$@"
}

# A bundle's note.js, as JSON: { "NOTE": …, "NOTE_TINT": … }.
page_note() {
  osascript -l JavaScript -e '
    ObjC.import("Foundation");
    function run(argv) {
      const page = {};
      new Function("window", $.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null).js)(page);
      return JSON.stringify(page);
    }' "$1/note.js"
}
# Sets the mode in a note's sidecar, as its window records it.
note_mode() {
  local sidecar=$notes/.scratchnstick/$1.json
  if [[ -e $sidecar ]]; then plutil -replace mode -string "$2" "$sidecar"; else mkdir -p "${sidecar:h}"; print -rn -- "{\"mode\":\"$2\"}" > "$sidecar"; fi
}

# The files a ui.json, or an action printed by a script (- for stdin), names
# that don't exist: its app icon and every file image, one per line.
missing_files() {
  json "$1" '(function walk(v) { if (!v || typeof v !== "object") return []; const own = v.type === "file" && typeof v.src === "string" ? [v.src] : []; return own.concat(typeof v.iconpath === "string" ? [v.iconpath] : [], Object.values(v).flatMap(walk)); })(d).filter((f) => !$.NSFileManager.defaultManager.fileExistsAtPath(f)).join("\n")'
}

# The note's text in a bundle's note.js, or "null".
page_text() { page_note "$1" | json - 'd.NOTE === null ? "null" : d.NOTE' }

# The components of a ui.json, as "id:type" for those with an id.
ids='(function walk(c) { return [c.id ? c.id + ":" + (c.type || "") : null].concat((c.components || []).flatMap(walk)).filter(Boolean); })(d.window ? d.window.root : d).join(" ")'
# A component of a ui.json, or of a replace action's top row, by its id, as
# JavaScript.
byid() { print -r -- "(function find(c) { if (c.id === \"$1\") return c; for (const x of c.components || []) { const f = find(x); if (f) return f; } })(d.window ? d.window.root : d.replace ? d.replace.ids.customise : d)" }
web=$(byid web)
editor=$(byid editor)
page=$(byid page)
customise=$(byid customise)
actions=$(byid actions)
content=$(byid content)
windowbuttons=$(byid windowbuttons)
closebtn=$(byid close)
titlestrip=$(byid titlestrip)
collapsedtitle=$(byid collapsedtitle)
menubtn=$(byid menu)
keyhints=$(byid keyhints)
# An icon button's image, as "<src> <size>" for a file (its path from icons/)
# or "<symbol>" for a symbol.
image='(b => b.image.type === "file" ? b.image.src.replace(/^.*\/icons\//, "icons/") + " " + b.image.size.width + "x" + b.image.size.height : b.image.type + " " + b.image.src)'

print -rn -- $'# Team meeting\n- Ship it\n' > "$notes/meeting.md"
print -rn -- $'Vars: {var:x} and {const:y}\n' > "$notes/vars.md"

# An existing note, quick: View by default.
bundle=$(open_note quick meeting)
expect "quick: the bundle is the note's, in the cache's quick folder" "$bundle" "$cache/quick/meeting.alfredui"
ui=$bundle/ui.json
expect "quick: a stack of the page's web view, the editor, the icon picker and the top row's two groups" "$(json $ui $ids)" "note:view content:view page:view web:webkitview editor:textarea pickercatcher:view iconpicker:view iconpickershadow:imageview iconpickerbox:view icon-none:button icon-sticky-note:button * icon-flag:button colourpicker:view colourpickershadow:imageview colourpickerbox:view colourmark-1:view colour-1:button * colourmark-6:view colour-6:button keyhints:view modehint:label hintseparator:label actionshint:label conflictbar:view conflictbarheight:view conflicttext:view conflicttitle:label conflictdetail:label conflictbuttons:view conflictfirst:button conflictsecond:button menuanchor:view titlestrip:view titlestripheight:view customise:view colourbox:view colour:button icon:button fontsize:button actions:view toggle:button stick:button menubutton:view menu:button"
expect "quick: the root and content are stacks filling the window" "$(json $ui 'd.window.root.layout + " " + d.window.root.components[0].layout + " " + d.window.root.components[0].constraints.stretch')" "stack stack both"
expect "quick: the colour and icon at the top left, the actions at the top right" "$(json $ui '['$customise', '$actions'].map(g => g.constraints.position + " " + JSON.stringify(g.constraints.insets)).join(" ")')" 'topleft {"top":5,"left":12} topright {"top":5,"right":42}'
expect "quick: the web view shows view.html, from opacity 0, links in the browser" "$(json $ui '['$web'.src, '$web'.opacity, '$web'.openlinksexternally].join(" ")')" "view.html 0 true"
expect "quick: the web view's changed runs changed.sh with its URL" "$(json $ui '['$web'.events[0].triggers, '$web'.events[0].action.src].concat('$web'.events[0].action.args).join(" ")')" "changed $scripts/changed.sh {value:web.src} meeting quick"
expect "quick: View's editor is hidden and empty, without focus" "$(json $ui '['$editor'.hidden, JSON.stringify('$editor'.text), Boolean('$editor'.focus)].join(" ")')" 'true "" false'
expect "quick: the editor's insets clear the top row and the key hints" "$(json $ui 'JSON.stringify('$editor'.constraints.insets)')" '{"top":38,"left":14,"right":10,"bottom":28}'
expect_exact "quick: key hints at the bottom right, in the buttons' grey for the appearance: Edit ↵ in View, a bullet, and Actions ⌘K" "$(json $ui '[JSON.stringify(('$keyhints').constraints), ('$keyhints').spacing, ('$keyhints').components.map(l => [l.text, l.font.size, l.colour, l.opacity].join(" ")).join(", ")].join(" | ")')" '{"position":"bottomright","insets":{"bottom":8,"right":12}} | 6 | Edit ↵ 12 #000000 0.498, • 12 #000000 0.498, Actions ⌘K 12 #000000 0.498'
expect_exact "quick: a strip along the top, under the top row, to drag Alfred's window by, with no double-click" "$(json $ui '[JSON.stringify(('$titlestrip').constraints), JSON.stringify(('$titlestrip').components[0].constraints), ('$titlestrip').events.map(e => e.triggers + " " + JSON.stringify(e.action.src)).join(", ")].join(" | ")')" '{"position":"top","stretch":"horizontal"} | {"size":{"width":1,"height":32}} | mousedown {}'
expect "quick: the page starts below the strip along the top, which the window is dragged by" "$(json $ui 'JSON.stringify(('$page').constraints)')" '{"stretch":"both","insets":{"top":32}}'
expect "quick: the page's view has ↩ (to Edit)" "$(json $ui '('$page').shortcuts.map(s => s.shortcut + " " + s.action.args[0]).join(" ")')" "↩ edit"
expect "quick: the page's note.js has the note" "$(page_text $bundle)" $'# Team meeting\n- Ship it'
expect "quick: the title is the note's" "$(json $ui 'd.window.title')" "Team meeting"
expect "quick: ⌘↩, ⌘D, ⌘I, ⌘⌫, ⌘K, ⌘1-⌘6 and the font size's, no ⎋" "$(json $ui 'd.window.root.shortcuts.map(s => s.shortcut).join(" ")')" "⌘↩ ⌘D ⌘I ⌘⌫ ⌘K ⌘1 ⌘2 ⌘3 ⌘4 ⌘5 ⌘6 ⌘= ⇧⌘= ⌘+ ⌘- ⌘0"
expect "quick: the quick size" "$(json $ui 'd.window.size.width + "x" + d.window.size.height')" "640x400"
expect "quick: not borderless" "$(json $ui '"borderless" in d.window || "cornerradius" in d.window')" "false"
expect "quick: no tint or appearance, so it takes Alfred's theme" "$(json $ui '"background" in d.window.root || "appearance" in d.window.root')" "false"
expect "actions run window.js by its absolute path" "$(json $ui 'd.window.root.events[0].action.src')" "$scripts/window.js"
expect "launched's args are strings" "$(json $ui 'd.window.root.events[0].action.args.join(" ")')" "launched meeting quick view"
expect "no template directives are left" "$(grep -c '"@' $ui || true)" "0"
expect "quick: no app icon, and every file it names exists" "$(json $ui '"iconpath" in d') $(missing_files $ui)" "false "
expect "context: notes folder, own and default font sizes, colour's slot, icon, the button icons' appearance, note icons" "$(json $bundle/context.json '[d.folder, d.ownFontSize, d.defaultFontSize, d.colour, d.icon, d.appearance, d.icons].join(" ")')" "$notes  14 1  light true"
expect_exact "context: the palette, from User Configuration" "$(json $bundle/context.json 'd.palette.map(c => [c.slot, c.label, c.tint, c.control].join(" ")).join(", ")')" "1 Yellow #FEF49C #DBC503, 2 Blue #ADF4FF #24D0E9, 3 Green #B2FFA1 #51BB51, 4 Pink #FFC7C7 #F87F7F, 5 Purple #B6CAFF #7D9BEB, 6 Grey #EEEEEE #A8A8A8"

# The page.
html=$bundle/view.html
mdit=$(grep -o 'src="file://[^"]*markdown-it[^"]*"' $html | sed 's/^src="file:\/\///; s/"$//')
expect "page: markdown-it from the workflow folder, which has it" "$mdit $([[ -f $mdit ]] && print exists)" "$workflow/vendor/markdown-it/markdown-it.umd.min.js exists"
expect_exact "page: markdown-it's licence is with it" "$(head -1 $workflow/vendor/markdown-it/LICENSE)" "Copyright (c) 2014 Vitaly Puzrin, Alex Kocharin."
expect_exact "page: quick, its font size from note.js" "$(grep -c '<html class="quick">' $html) $(grep -o 'font: var(--font-size, 14px)' $html) $(page_note $bundle | json - d.NOTE_FONT_SIZE)" "1 font: var(--font-size, 14px) 14"
expect "page: links the theme stylesheet" "$(grep -o 'const theme = .*;' $html)" "const theme = \"file://$cache/theme.css\";"
expect "page: note.js's version, for a load without ?v=" "$(grep -o '"?v=[0-9a-z]*"' $html)" '"?v=[0-9a-z]*"'
expect "page: note-tasks.js and view.js are inlined, and every token filled" "$(grep -c 'function noteTaskRule' $html) $(grep -c 'function startNotePage' $html) $(grep -c '@[A-Za-z]*@' $html || true)" "1 1 0"
expect "page: note.js has the tint" "$(page_note $bundle | json - d.NOTE_TINT)" "#FEF49C"

# Sticky, with settings.
note_mode meeting edit
bundle=$(open_note font_size=17 stick meeting)
expect "sticky: the bundle is in the cache's windows folder" "$bundle" "$cache/windows/meeting.alfredui"
ui=$bundle/ui.json
expect "sticky: the same layout, without Stick" "$(json $ui $ids)" "note:view content:view page:view web:webkitview editor:textarea pickercatcher:view iconpicker:view iconpickershadow:imageview iconpickerbox:view icon-none:button * icon-flag:button colourpicker:view colourpickershadow:imageview colourpickerbox:view colourmark-1:view colour-1:button * colourmark-6:view colour-6:button conflictbar:view conflictbarheight:view conflicttext:view conflicttitle:label conflictbuttons:view conflictfirst:button conflictsecond:button menuanchor:view collapsedtitle:label titlestrip:view titlestripheight:view customise:view colourbox:view colour:button icon:button fontsize:button actions:view toggle:button windowbuttons:view close:button menubutton:view menu:button"
expect "sticky: resizable down to the collapsed height" "$(json $ui '[d.window.minsize.width, d.window.minsize.height].join(" ")')" "220 32"
expect "sticky: borderless, with rounded corners" "$(json $ui '[d.window.borderless, d.window.cornerradius].join(" ")')" "true 10"
expect "sticky: the close button at the top left, then the colour and icon, level with the actions" "$(json $ui '['$windowbuttons', '$customise', '$actions'].map(g => g.constraints.position + " " + JSON.stringify(g.constraints.insets)).join(" ")') $(json $ui '('$windowbuttons').components.map(b => b.id).join(",")')" 'topleft {"top":5,"left":9} topleft {"top":5,"left":44} topright {"top":5,"right":42} close'
expect_exact "sticky: the close button shows the close icon and closes the window" "$(json $ui '['$image'('$closebtn'), '$closebtn'.tooltip, '$closebtn'.accessibility.label, JSON.stringify('$closebtn'.events)].join(" | ")')" "icons/lucide/close-light.svg 15x15 | Close (⌘W) | Close | "'[{"triggers":"actioned","action":{"type":"json","src":{"finish":{}}}}]'
expect "sticky: tinted, in the light appearance" "$(json $ui 'd.window.root.background + " " + d.window.root.appearance')" "#FEF49C light"
expect "sticky: ⌘↩, ⌘I, ⎋, ⌘W, ⇧⌘W, ⌘⌫, ⌘K, ⌘1-⌘6 and the font size's, no ⌘D" "$(json $ui 'd.window.root.shortcuts.map(s => s.shortcut).join(" ")')" "⌘↩ ⌘I ⎋ ⌘W ⇧⌘W ⌘⌫ ⌘K ⌘1 ⌘2 ⌘3 ⌘4 ⌘5 ⌘6 ⌘= ⇧⌘= ⌘+ ⌘- ⌘0"
expect_exact "sticky: ⌘W closes the window" "$(json $ui 'JSON.stringify(d.window.root.shortcuts.find(s => s.shortcut === "⌘W").action)')" '{"type":"json","src":{"finish":{}}}'
expect_exact "sticky: ⇧⌘W closes it and unsticks the note" "$(json $ui 'd.window.root.shortcuts.find(s => s.shortcut === "⇧⌘W").action.args.slice(0, 1).concat(d.window.root.shortcuts.find(s => s.shortcut === "⇧⌘W").action.args.slice(2)).join(" ")')" "unstick sticky {value:editor.text}"
expect "sticky: the font size is a number" "$(json $ui 'typeof '$editor'.font.size + " " + '$editor'.font.size')" "number 17"
expect "sticky: the editor's insets clear the top row" "$(json $ui ''$editor'.constraints.insets.top')" "34"
expect "sticky: the page starts below the top row, so the window drags by the strip above" "$(json $ui '('$page').constraints.insets.top')" "28"
expect "sticky: Edit (the sidecar's mode): the editor shown with the text and focus" "$(json $ui '[Boolean('$editor'.hidden), '$editor'.focus, '$editor'.text].join(" ")')" $'false true # Team meeting\n- Ship it'
expect "sticky: Edit: the page has no note, so it shows nothing" "$(page_text $bundle)" "null"
expect "sticky: the page is sticky, without the theme, and note.js has the font size" "$(grep -c '<html class="sticky">' $bundle/view.html) $(grep -o 'const theme = .*;' $bundle/view.html) $(page_note $bundle | json - d.NOTE_FONT_SIZE)" "1 const theme = null; 17"
expect "font_size is kept within 11-20" "$(json "$(open_note font_size=40 stick meeting)/context.json" 'd.defaultFontSize')" "20"
expect "sticky_corner_radius: the corner radius, rounded, within 0-16" "$(for r in 12 7.6 40 -3 x; do json "$(open_note sticky_corner_radius=$r stick meeting)/ui.json" d.window.cornerradius; done | tr '\n' ' ')" "12 8 16 0 10 "

# Placeholders in a note's text are escaped in the window, but not in the page.
note_mode vars edit
ui=$(open_note quick vars)/ui.json
expect "{var: and {const: are escaped with a word joiner" "$(json $ui ''$editor'.text')" "Vars: {${wj}var:x} and {${wj}const:y}"
note_mode vars view
expect "the page's text isn't escaped" "$(page_text "$(open_note quick vars)")" "Vars: {var:x} and {const:y}"
print -rn -- $'</script><b>"Quotes"</b>\n {value:x}\n' > "$notes/script.md"
expect "the page's text keeps </script>, quotes and U+2028" "$(page_text "$(open_note quick script)")" $'</script><b>"Quotes"</b>\n {value:x}'

# New notes.
id1=$(basename "$(open_note new=1 quick 'Buy milk')" .alfredui)
expect "a new note's ID is the time" "$id1" "20[0-9][0-9][01][0-9][0-3][0-9]-[0-2][0-9][0-5][0-9][0-5][0-9]"
# A new note that's open but not saved may have only its sticky bundle: an ID
# with one is taken. Bundles for the next few seconds' IDs make the next new
# note -2.
for s in {0..9}; do mkdir -p "$cache/windows/$(date -v+${s}S +%Y%m%d-%H%M%S).alfredui"; done
id2=$(basename "$(open_note new=1 quick '')" .alfredui)
expect "an ID whose sticky bundle exists is taken" "$id2" "20[0-9][0-9][01][0-9][0-3][0-9]-[0-2][0-9][0-5][0-9][0-5][0-9]-2"
expect_exact "a new note opens in Edit with its text, as a heading" "$(json $cache/quick/$id1.alfredui/ui.json '[Boolean('$editor'.hidden), JSON.stringify('$editor'.text)].join(" ")') $(page_text $cache/quick/$id1.alfredui)" 'false "# Buy milk\n\n" null'
expect_exact "a new note's quick view, in Edit: the key hints name ⌘↵ for Preview" "$(json $cache/quick/$id1.alfredui/ui.json '('$keyhints').components.map(l => l.text).join(", ")')" "Preview ⌘↵, •, Actions ⌘K"
id5=$(basename "$(open_note new=1 quick $'Line one\n  Line two  \n')" .alfredui)
expect_exact "a new note from text that isn't a heading keeps it exactly" "$(json $cache/quick/$id5.alfredui/ui.json '[Boolean('$editor'.hidden), JSON.stringify('$editor'.text)].join(" ")')" 'false "Line one\n  Line two  \n"'
expect "a new note isn't written until saved" "$(ls $notes | tr '\n' ' ')" "meeting.md script.md vars.md "
# A new sticky note is saved with its starting text as it opens, so the lists
# show it while its window is open; a blank one isn't written.
idst=$(basename "$(open_note new=1 stick 'Sticky from a keyword')" .alfredui)
expect_exact "a new sticky note with text is saved as it opens, with a sidecar" "$(<"$(note_file $idst)") $([[ -e $notes/.scratchnstick/$idst.json ]] && print sidecar)" "# Sticky from a keyword sidecar"
idsb=$(basename "$(open_note new=1 stick '')" .alfredui)
expect "a new blank sticky note isn't written" "$(ls -A $notes $notes/.scratchnstick | grep -c $idsb || true)" "0"
# A new sticky note's window is sized to its text (fittedNoteSize in
# text-rules.js; its cases are in test-storage.js), in the 14 pt system
# monospaced font, which is 17 pt a line and 8.65 pt a character: 25 short
# lines are 25 × 17 + 44 pt of insets, plus the 32 pt the window comes out
# short; a 60-column line of code is 60 × 8.65 + 34 pt wide.
size='d.window.size.width + "x" + d.window.size.height'
expect "a new sticky note's usual size, for short text" "$(json $cache/windows/$idst.alfredui/ui.json $size)" "360x320"
expect "…and for a blank one" "$(json $cache/windows/$idsb.alfredui/ui.json $size)" "360x320"
idsl=$(basename "$(open_note new=1 stick "$(for i in {1..25}; print -r -- "- item $i")")" .alfredui)
expect "a new sticky note with more lines is taller" "$(json $cache/windows/$idsl.alfredui/ui.json $size)" "360x501"
idsc=$(basename "$(open_note new=1 stick $'```\n'"$(repeat 60 printf x)"$'\n```')" .alfredui)
expect "a new sticky note with wide code is wider" "$(json $cache/windows/$idsc.alfredui/ui.json $size)" "554x320"
# An existing note stuck for the first time, with no sticky bundle yet, is
# sized to its text too, at its own font size if it has one. Once it has a
# bundle, whose path Alfred UI keys the window's saved frame on, it isn't.
# A file's last newline is a line too, as the editor shows: 26 lines here.
for i in {1..25}; print -r -- "- item $i" >> $notes/longlist.md
expect "an existing note stuck for the first time is sized to its text" "$(json "$(open_note stick longlist)/ui.json" $size)" "360x518"
expect "…but not once it has a sticky bundle" "$(json "$(open_note stick longlist)/ui.json" $size)" "360x320"
for i in {1..12}; print -r -- "- item $i" >> $notes/bigfont.md
expect "…a note that fits at the default font size keeps the usual size" "$(json "$(open_note stick bigfont)/ui.json" $size)" "360x320"
rm -rf -- $cache/windows/bigfont.alfredui
print -r -- '{ "fontSize": 28 }' > $notes/.scratchnstick/bigfont.json
expect "…and is measured at its own font size" "$(json "$(open_note stick bigfont)/ui.json" $size)" "360x505"
# A note opening in Preview has its table rows measured as Preview draws
# them, taller than in Edit: 16 rows and the last newline are 17 lines in
# Edit, and in Preview 15 rows at 1.5 lines, the delimiter row at none and
# the last newline, 23.5, each 17 pt, plus 76 pt.
{ print -r -- $'| Key | Action |\n| --- | --- |'; for i in {1..14}; print -r -- "| k$i | a$i |" } > $notes/tablenote.md
print -r -- '{ "mode": "edit" }' > $notes/.scratchnstick/tablenote.json
expect "…a table opening in Edit: a line a row" "$(json "$(open_note stick tablenote)/ui.json" $size)" "360x365"
rm -rf -- $cache/windows/tablenote.alfredui
print -r -- '{ "mode": "view" }' > $notes/.scratchnstick/tablenote.json
expect "…in Preview: taller" "$(json "$(open_note stick tablenote)/ui.json" $size)" "360x476"
rm -rf -- $notes/{longlist,bigfont,tablenote}.md $notes/.scratchnstick/{longlist,bigfont,tablenote}.json $cache/windows/{longlist,bigfont,tablenote}.alfredui
rm -rf -- "$(note_file $idst)" $notes/.scratchnstick/$idst.json $cache/windows/$idst.alfredui $cache/windows/$idsb.alfredui
rm -rf -- "$(note_file $idsl)" $notes/.scratchnstick/$idsl.json $cache/windows/$idsl.alfredui "$(note_file $idsc)" $notes/.scratchnstick/$idsc.json $cache/windows/$idsc.alfredui
expect "open.js sets open_window, clears new and stick_note" "$(env notes_folder=$notes alfred_workflow_data=$notes.data alfred_workflow_cache=$cache new=1 $scripts/open.js quick x | json - 'JSON.stringify(d.alfredworkflow.variables)')" '{"open_window":"1","new":"","stick_note":"","stick_mode":"","close_view":""}'

# window.js: launched, save, toggle, edit, view, quit.
bundle1=$cache/quick/$id1.alfredui
window_js launched "$id1" quick edit
expect "launched records form, process and mode" "$(json $cache/state/$id1.json 'd.form + " " + (d.pid === '$$' ? "this shell" : d.pid) + " " + d.mode')" "quick this shell edit"
window_js save "$id1" quick "Buy milk {${wj}var:x}"
expect "save writes the text, unescaped" "$(cat "$(note_file $id1)")" "Buy milk {var:x}"
update=$(window_js toggle "$id1" quick "Buy oat milk")
expect "toggle to View: saves first" "$(cat "$(note_file $id1)")" "Buy oat milk"
expect "a save renames the note's file for its title, keeping its state and bundle" "$(note_file $id1) $([[ -e $cache/state/$id1.json && -e $bundle1 ]] && print kept)" "$notes/$id1 Buy oat milk.md kept"
expect "toggle to View: updates the toggle button, the editor and the web view" "$(print -r -- $update | json - 'Object.keys(d.update.ids).sort().join(" ")')" "editor toggle web"
expect_exact "toggle to View, quick: replaces the key hints, which name ↵ for Edit" "$(print -r -- $update | json - 'Object.keys(d.replace.ids).join(" ") + " | " + d.replace.ids.keyhints.components.map(l => l.text).join(", ")')" "keyhints | Edit ↵, •, Actions ⌘K"
expect "toggle to View: hides the editor" "$(print -r -- $update | json - 'JSON.stringify(d.update.ids.editor)')" '{"hidden":true}'
expect "toggle to View: reloads the page by its absolute URL, with a version" "$(print -r -- $update | json - 'Object.keys(d.update.ids.web).join(" ") + " " + d.update.ids.web.src')" "src file://$bundle1/view.html?v=*.*"
expect "toggle to View: the page's note.js has the saved text" "$(page_text $bundle1)" "Buy oat milk"
expect_exact "toggle to View: the button shows Edit" "$(print -r -- $update | json - '[d.update.ids.toggle.image.src, d.update.ids.toggle.tooltip, d.update.ids.toggle.accessibility.label].join(" ")')" "$workflow/icons/lucide/pencil-light.svg Edit (↩) Edit"
expect "toggle: the mode is in the state and the sidecar" "$(json $cache/state/$id1.json d.mode) $(json $notes/.scratchnstick/$id1.json d.mode)" "view view"
window_js save "$id1" quick "Buy oat"
expect "save in View (typing stopped after the switch): nothing saved" "$(cat "$(note_file $id1)")" "Buy oat milk"
window_js quit "$id1" quick "Buy oat"
expect "quit in View: no save from the hidden editor's text" "$(cat "$(note_file $id1)")" "Buy oat milk"
expect "quit removes the state" "$([[ -e $cache/state/$id1.json ]] && print there || print gone)" "gone"
expect "toggle with no state: nothing, and nothing saved" "$(window_js toggle "$id1" quick "") $(cat "$(note_file $id1)")" " Buy oat milk"
window_js save "$id1" quick ""
expect "save with no state: blank text isn't saved" "$(cat "$(note_file $id1)")" "Buy oat milk"
bundle1=$(open_note stick "$id1")
update=$(window_js launched "$id1" sticky view; window_js toggle "$id1" sticky "")
expect "launched, sticky: marks the note sticky in its sidecar" "$(json $notes/.scratchnstick/$id1.json d.sticky)" "true"
expect "toggle, sticky: no key hints to replace" "$(print -r -- $update | json - '"replace" in d')" "false"
expect "toggle to Edit: fades out the web view" "$(print -r -- $update | json - 'JSON.stringify(d.update.ids.web)')" '{"opacity":0}'
expect "toggle to Edit: shows the editor with the file's text and focus" "$(print -r -- $update | json - '[d.update.ids.editor.hidden, d.update.ids.editor.focus, d.update.ids.editor.text].join(" ")')" "false true Buy oat milk"
expect_exact "toggle to Edit: the button shows Preview" "$(print -r -- $update | json - '[d.update.ids.toggle.image.src, d.update.ids.toggle.tooltip].join(" ")')" "$workflow/icons/lucide/eye-light.svg Preview (⌘↩)"
expect "edit in Edit: nothing" "$(window_js edit "$id1" sticky "")" ""
update=$(window_js view "$id1" sticky "Buy oat milk!")
src1=$(print -r -- $update | json - d.update.ids.web.src)
expect "view in Edit: saves, then reloads the page with the saved text" "$(cat "$(note_file $id1)") $src1 $(page_text $bundle1) $(json $cache/state/$id1.json d.mode)" "Buy oat milk! file://$bundle1/view.html?v=* Buy oat milk! view"
expect "view in View: nothing, and nothing saved" "$(window_js view "$id1" sticky "") $(cat "$(note_file $id1)")" " Buy oat milk!"
update=$(window_js edit "$id1" sticky "")
expect "edit in View: the editor with the file's text" "$(print -r -- $update | json - 'd.update.ids.editor.text') $(json $cache/state/$id1.json d.mode)" "Buy oat milk! edit"
src2=$(window_js view "$id1" sticky "Buy oat milk!" | json - d.update.ids.web.src)
expect "view again with the same text: a new URL, so the page reloads" "$([[ $src1 != $src2 ]] && print different)" "different"
window_js edit "$id1" sticky "" >/dev/null
window_js quit "$id1" sticky "Buy oat milk and bread"
expect "quit in Edit: saves" "$(cat "$(note_file $id1)")" "Buy oat milk and bread"
expect "quit records the window's mode in the sidecar" "$(json $notes/.scratchnstick/$id1.json d.mode)" "edit"
expect "quit, sticky: the note stays sticky" "$(json $notes/.scratchnstick/$id1.json d.sticky)" "true"
expect "quit, sticky: keeps the state, with when it closed" "$(json $cache/state/$id1.json '[d.form, d.mode, Math.abs(Date.now() - d.closed) < 60000].join(" ")')" "sticky edit true"
expect "a closed state isn't an open window: its actions do nothing" "$(window_js menu "$id1" sticky "")" ""
# The forget timer, which Alfred starts with the `forget` trigger (here, with
# no Alfred, run directly, with a 1 s grace).
forget() { "$scripts/forget.sh" "$(json $cache/state/$1.json d.closed) 1 $cache/state/$1.json" }
forget "$id1"
expect "the forget timer removes the closed state after the grace" "$([[ -e $cache/state/$id1.json ]] && print there || print gone)" "gone"
open_note stick "$id1" >/dev/null
window_js launched "$id1" sticky edit
window_js quit "$id1" sticky "Buy oat milk and bread"
closed=$(json $cache/state/$id1.json d.closed)
window_js launched "$id1" sticky edit
"$scripts/forget.sh" "$closed 1 $cache/state/$id1.json"
expect "a note reopened before its timer ends keeps its new state" "$(json $cache/state/$id1.json '"closed" in d')" "false"
window_js quit "$id1" sticky "Buy oat milk and bread"
print -rn -- $'Blank soon\n' > "$notes/blanksticky.md"
open_note stick blanksticky >/dev/null
window_js launched blanksticky sticky edit
window_js quit blanksticky sticky ""
expect "quit, sticky, with the note left blank: deleted, and the state with it" "$([[ -e $notes/blanksticky.md ]] && print there || print gone) $([[ -e $cache/state/blanksticky.json ]] && print there || print gone)" "gone gone"
expect "the next open uses the remembered mode" "$(json "$(open_note quick $id1)/ui.json" 'Boolean('$editor'.hidden)')" "false"
window_js launched "$id1" quick edit
expect "launched, quick: the note is still sticky while the view is open" "$(json $notes/.scratchnstick/$id1.json d.sticky)" "true"
window_js quit "$id1" quick "Buy oat milk and bread"
expect "quit, quick: the note stays sticky" "$(json $notes/.scratchnstick/$id1.json d.sticky)" "true"
open_note stick "$id1" >/dev/null
window_js launched "$id1" sticky edit
expect_exact "unstick (Close and Unstick): closes the window" "$(window_js unstick "$id1" sticky "")" '{"finish":{}}'
window_js quit "$id1" sticky "Buy oat milk and bread"
expect "quit after Close and Unstick: saves, unsticks the note, and removes the state rather than keeping it" "$(cat "$(note_file $id1)") | $(json $notes/.scratchnstick/$id1.json '"sticky" in d') | $([[ -e $cache/state/$id1.json ]] && print there || print gone)" "Buy oat milk and bread | false | gone"
expect "unstick with no state, or in a quick view: nothing" "$(window_js unstick "$id1" sticky ""; window_js launched "$id1" quick edit; window_js unstick "$id1" quick "")" ""
window_js quit "$id1" quick "Buy oat milk and bread"
idbs=$(basename "$(open_note new=1 stick '')" .alfredui)
window_js launched "$idbs" sticky edit
expect "launched, sticky, a blank new note: no sidecar yet" "$([[ -e $notes/.scratchnstick/$idbs.json ]] && print there || print gone)" "gone"
window_js save "$idbs" sticky "Typed later"
window_js quit "$idbs" sticky "Typed later"
expect "quit, sticky, a new note saved after it opened: marked sticky" "$(json $notes/.scratchnstick/$idbs.json d.sticky)" "true"
rm -rf -- "$(note_file $idbs)" $notes/.scratchnstick/$idbs.json $cache/windows/$idbs.alfredui $cache/state/$idbs.json

# Collapsing a sticky window.
print -rn -- $'# Groceries\n- milk\n' > "$notes/groceries.md"
bundle=$(open_note stick groceries)
ui=$bundle/ui.json
expect_exact "sticky: the title is hidden, cut off at its end" "$(json $ui '[('$collapsedtitle').hidden, ('$collapsedtitle').text, ('$collapsedtitle').linebreak].join(" | ")')" "true | Groceries | truncatetail"
expect_exact "sticky: a strip along the top, the collapsed height, over the title and under the top row, whose double-click collapses" "$(json $ui '[JSON.stringify(('$titlestrip').constraints), JSON.stringify(('$titlestrip').components[0].constraints), d.window.root.components.map(c => c.id).join(","), ('$titlestrip').events.map(e => e.triggers + " " + JSON.stringify(e.action.type === "json" ? e.action.src : e.action.args)).join(", ")].join(" | ")')" '{"position":"top","stretch":"horizontal"} | {"size":{"width":1,"height":32}} | content,conflictbar,menuanchor,collapsedtitle,titlestrip,customise,actions,windowbuttons,menubutton | mousedown {}, doubleclicked ["collapse","groceries","sticky","{value:editor.text}"]'
expect "collapse in a quick view: nothing" "$(window_js collapse meeting quick "")" ""
window_js launched groceries sticky view
update=$(window_js collapse groceries sticky "")
expect_exact "collapse: hides the note and the top row's groups, to the collapsed height" "$(print -r -- $update | json - '[["content", "customise", "actions"].map(k => d.update.ids[k].hidden).join(), Object.keys(d.update.ids).sort().join(), JSON.stringify(d.window)].join(" | ")')" 'true,true,true | actions,content,customise | {"resize":{"height":32}}'
expect_exact "collapse: the title is replaced, shown, with the note's title, cut off at its end" "$(print -r -- $update | json - '[d.replace.ids.collapsedtitle.hidden, d.replace.ids.collapsedtitle.text, d.replace.ids.collapsedtitle.linebreak, JSON.stringify(d.replace.ids.collapsedtitle.font), JSON.stringify(d.replace.ids.collapsedtitle.constraints)].join(" | ")')" 'false | Groceries | truncatetail | {"size":13,"weight":"semibold"} | {"stretch":"horizontal","insets":{"top":8,"left":39,"right":42}}'
expect "collapse: in the state, the sidecar and the context, with the default height to expand to (no window to measure here)" "$(json $cache/state/groceries.json d.collapsed) $(json $notes/.scratchnstick/groceries.json d.collapsed) $(json $bundle/context.json d.collapsed)" "true 288 288"
expect "collapsed: the Edit / View switch does nothing" "$(window_js toggle groceries sticky "") $(json $cache/state/groceries.json d.mode)" " view"
expect "collapsed: picker.sh opens no drop-down" "$(env alfred_workflow_cache=$cache "$scripts/picker.sh" toggle groceries sticky colour) $([[ -e $cache/state/groceries.picker ]] && print open || print closed)" " closed"
expect "collapsed: Esc still closes the window" "$(env alfred_workflow_cache=$cache "$scripts/picker.sh" escape groceries sticky)" '{"finish":{}}'
expect "collapsed: a colour change gives a hidden customise group" "$(window_js colour groceries sticky 2 | json - 'd.replace.ids.customise.hidden')" "true"
expect_exact "collapsed: launched gives it the collapsed height" "$(window_js launched groceries sticky view)" '{"window":{"resize":{"height":32}}}'
expect "collapsed: launched keeps it collapsed in the state" "$(json $cache/state/groceries.json d.collapsed)" "true"
expect "reopened sticky: collapsed, the note and groups hidden, the title shown" "$(json "$(open_note stick groceries)/ui.json" '[('$content').hidden, ('$customise').hidden, ('$actions').hidden, ('$collapsedtitle').hidden, Boolean(('$titlestrip').hidden)].join(" ")')" "true true true false false"
expect "a quick view of a collapsed note isn't collapsed" "$(json "$(open_note quick groceries)/ui.json" '[Boolean(('$content').hidden), JSON.stringify(d).includes("collapse")].join(" ")')" "false false"
update=$(window_js collapse groceries sticky "")
expect_exact "expand: shows the note and the groups, hides the title, back to the recorded height" "$(print -r -- $update | json - '[["content", "customise", "actions"].map(k => d.update.ids[k].hidden).join(), d.update.ids.collapsedtitle.hidden, JSON.stringify(d.window), "replace" in d, "editor" in d.update.ids].join(" | ")')" 'false,false,false | true | {"resize":{"height":288}} | false | false'
expect "expand: not collapsed in the state, the sidecar or the context" "$(json $cache/state/groceries.json d.collapsed) $(json $notes/.scratchnstick/groceries.json '"collapsed" in d') $(json $bundle/context.json d.collapsed)" "false false null"
expect "expanded: launched leaves the size alone" "$(window_js launched groceries sticky view)" ""
window_js edit groceries sticky "" >/dev/null
window_js collapse groceries sticky $'# Groceries\n- milk\n- eggs\n' >/dev/null
expect_exact "collapse in Edit: saves the editor's text first" "$(cat $notes/groceries.md)" $'# Groceries\n- milk\n- eggs'
expect_exact "expand in Edit: the caret back in the editor" "$(window_js collapse groceries sticky "" | json - 'JSON.stringify(d.update.ids.editor)')" '{"focus":true}'
window_js quit groceries sticky $'# Groceries\n- milk\n- eggs\n'

# The actions menu (… or ⌘K), and Move to Trash from it.
menu_items='(function items(list) { return list.map(i => i.type === "separator" ? "—" : i.submenu ? i.text + " ▸ (" + items(i.submenu).join(" / ") + ")" : i.text + (i.action ? "" : " [off]")); })(d.popupmenu.menu).join(" | ")'
expect_exact "menu: the … button and ⌘K both run window.js menu" "$(json $ui '[('$menubtn').tooltip, ('$menubtn').events[0].action.args.join(","), d.window.root.shortcuts.find(s => s.shortcut === "⌘K").action.args.join(",")].join(" | ")')" "Actions (⌘K) | menu,groceries,sticky,{value:editor.text} | menu,groceries,sticky,{value:editor.text}"
expect_exact "⌘⌫ runs window.js trash, as Move to Trash does" "$(json $ui 'd.window.root.shortcuts.find(s => s.shortcut === "⌘⌫").action.args.join(",")')" "trash,groceries,sticky,{value:editor.text}"
expect "menu with no state: nothing" "$(window_js menu groceries sticky)" ""
window_js launched groceries sticky view
update=$(window_js menu groceries sticky)
expect_exact "menu, sticky in View: Collapse, Edit, Close, Close and Unstick, Move to Trash, Share, Copy as Rich Text and Copy as Markdown Text, at the anchor" "$(print -r -- $update | json - 'd.popupmenu.src + " | " + '$menu_items)" "menuanchor | Collapse | Edit (↩) | Close (⌘W) | Close and Unstick (⇧⌘W) | — | Move to Trash (⌘⌫) | — | Share… | Copy as Rich Text | Copy as Markdown Text"
expect_exact "menu: each item's action" "$(print -r -- $update | json - 'd.popupmenu.menu.flatMap(i => i.submenu || [i]).filter(i => i.action).map(i => i.action.type === "script" ? i.action.args.join(",") : JSON.stringify(i.action.src)).join(" | ")')" 'collapse,groceries,sticky,{value:editor.text} | toggle,groceries,sticky,{value:editor.text} | {"finish":{}} | unstick,groceries,sticky,{value:editor.text} | trash,groceries,sticky,{value:editor.text} | share,groceries,sticky,{value:editor.text} | copyrich,groceries,sticky,{value:editor.text} | copytext,groceries,sticky,{value:editor.text}'
window_js collapse groceries sticky "" >/dev/null
expect_exact "menu, collapsed: Expand, and Edit greyed out" "$(window_js menu groceries sticky | json - $menu_items)" "Expand | Edit (↩) [off] | Close (⌘W) | Close and Unstick (⇧⌘W) | — | Move to Trash (⌘⌫) | — | Share… | Copy as Rich Text | Copy as Markdown Text"
window_js collapse groceries sticky "" >/dev/null
window_js quit groceries sticky ""
print -rn -- $'Quick menu\n' > "$notes/quickmenu.md"
open_note quick quickmenu >/dev/null
window_js launched quickmenu quick edit
expect_exact "menu, quick view in Edit: Stick to Desktop for Collapse, Preview, and Close with Esc" "$(window_js menu quickmenu quick "Quick menu" | json - $menu_items)" "Stick to Desktop (⌘D) | Preview (⌘↩) | Close (⎋) | — | Move to Trash (⌘⌫) | — | Share… | Copy as Rich Text | Copy as Markdown Text"
expect_exact "menu, a blank note in Edit: sharing and copying greyed out" "$(window_js menu quickmenu quick "  " | json - $menu_items)" "Stick to Desktop (⌘D) | Preview (⌘↩) | Close (⎋) | — | Move to Trash (⌘⌫) | — | Share… [off] | Copy as Rich Text [off] | Copy as Markdown Text [off]"
expect_exact "share, in Edit: saves first, then shares the note's file" "$(window_js share quickmenu quick $'Quick menu {var:x}\n' | json - 'JSON.stringify(d)') $(cat $notes/quickmenu.md)" '{"share":{"src":"'$notes'/quickmenu.md"}} Quick menu {var:x}'
expect "share and copy a blank note: nothing" "$(window_js share quickmenu quick "  ")$(window_js copyrich quickmenu quick "  ")$(window_js copytext quickmenu quick "  ")" ""
print -rn -- $'Quick menu\n' > "$notes/quickmenu.md"
expect_exact "quick: ⌘⌫ runs window.js trash" "$(json $cache/quick/quickmenu.alfredui/ui.json 'd.window.root.shortcuts.find(s => s.shortcut === "⌘⌫").action.args.join(",")')" "trash,quickmenu,quick,{value:editor.text}"
expect_exact "menu, quick view: Stick to Desktop sticks, as ⌘D does" "$(window_js menu quickmenu quick | json - 'd.popupmenu.menu[0].action.args.join(",")')" "stick,quickmenu,quick,{value:editor.text}"
expect_exact "menu, quick view: Close finishes with close_view" "$(window_js menu quickmenu quick | json - 'JSON.stringify(d.popupmenu.menu[2].action.src)')" '{"finish":{"variables":{"close_view":"1"}}}'
expect_exact "open.js with close_view: opens nothing" "$(env notes_folder=$notes alfred_workflow_data=$notes.data alfred_workflow_cache=$cache close_view=1 $scripts/open.js stick quickmenu | json - 'JSON.stringify([d.alfredworkflow.arg, d.alfredworkflow.variables.open_window, d.alfredworkflow.variables.close_view])')" '["","",""]'
window_js quit quickmenu quick "Quick menu"
idt=$(basename "$(open_note new=1 stick '')" .alfredui)
window_js launched "$idt" sticky edit
expect_exact "trash, a note never saved: deleted outright, and the window closes" "$(window_js trash "$idt" sticky "  ") $(ls -A $notes $notes/.scratchnstick | grep -c $idt || true) $(json $cache/state/$idt.json d.trashed)" '{"finish":{}} 0 true'
window_js quit "$idt" sticky "Typed after"
expect "trashed, then quit: nothing saved back, state and bundle gone" "$(ls -A $notes | grep -c $idt || true) $([[ -e $cache/state/$idt.json ]] && print there || print gone) $([[ -e $cache/windows/$idt.alfredui ]] && print there || print gone)" "0 gone gone"
print -rn -- '   ' > "$notes/blankquick.md"
open_note quick blankquick >/dev/null
window_js launched blankquick quick view
expect_exact "trash, a blank note in a quick view: deleted outright, closing with close_view" "$(window_js trash blankquick quick "") $([[ -e $notes/blankquick.md ]] && print there || print gone)" '{"finish":{"variables":{"close_view":"1"}}} gone'
window_js quit blankquick quick ""
expect "trash with no state: nothing, and the note stays" "$(window_js trash quickmenu quick "") $([[ -e $notes/quickmenu.md ]] && print there || print gone)" " there"

window_js launched "$id2" quick edit
window_js quit "$id2" quick "  "
expect "quit with a blank new note: nothing saved, no sidecar, bundle removed" "$(ls -A $notes $notes/.scratchnstick | grep -c $id2 || true) $([[ -e $cache/quick/$id2.alfredui ]] && print there || print gone)" "0 gone"
id4=$(basename "$(open_note new=1 quick 'Never switched')" .alfredui)
window_js launched "$id4" quick edit
window_js quit "$id4" quick "Never switched"
expect "quit of a new note never switched: Edit recorded, and it reopens in Edit" "$(json $notes/.scratchnstick/$id4.json d.mode) $(json "$(open_note quick $id4)/ui.json" 'Boolean('$editor'.hidden)')" "edit false"
print -rn -- "From another app" > "$notes/elsewhere.md"
expect "a note never open in a window opens in View, quick and sticky" "$(json "$(open_note quick elsewhere)/ui.json" 'Boolean('$editor'.hidden)') $(json "$(open_note stick elsewhere)/ui.json" 'Boolean('$editor'.hidden)')" "true true"
window_js quit elsewhere quick ""
expect "quit with no state: no mode recorded" "$(json $notes/.scratchnstick/elsewhere.json '"mode" in d')" "false"

# stick: Stick or ⌘D in a quick view saves before finishing, so the stick route
# finds the text on disk without waiting for the view's quit, and the sticky
# window carries on in the view's mode.
id3=$(basename "$(open_note new=1 quick 'Sticky straight away')" .alfredui)
window_js launched "$id3" quick edit
stickbutton=$(byid stick)
expect "quick: ⌘D and the Stick button run window.js stick with the editor's text" "$(json $cache/quick/$id3.alfredui/ui.json '[d.window.root.shortcuts.find(s => s.shortcut === "⌘D").action, ('$stickbutton').events[0].action].map(a => [a.src].concat(a.args).join(" ")).join(" | ")')" "$scripts/window.js stick $id3 quick {value:editor.text} | $scripts/window.js stick $id3 quick {value:editor.text}"
finish=$(window_js stick "$id3" quick "Sticky straight away {${wj}var:x}")
expect "stick in Edit: saves the editor's text, unescaped, before finishing" "$(cat "$(note_file $id3)")" "Sticky straight away {var:x}"
expect "stick: finishes with stick_note, the escaped ID, and stick_mode, the view's mode" "$(print -r -- $finish | json - 'JSON.stringify(d)')" '{"finish":{"variables":{"stick_note":"'$id3'","stick_mode":"edit"}}}'
window_js quit "$id3" quick "Sticky straight away {${wj}var:x}"
ui=$(open_note stick_note=$id3 stick_mode=edit stick '')/ui.json
expect "stick: open.js sticks the saved text, in Edit" "$(json $ui '[Boolean('$editor'.hidden), '$editor'.text].join(" ")')" "false Sticky straight away {${wj}var:x}"
expect "stick: without stick_mode, the sticky window opens in the sidecar's mode, recorded by quit" "$(json $notes/.scratchnstick/$id3.json d.mode) $(json "$(open_note stick_note=$id3 stick '')/ui.json" 'Boolean('$editor'.hidden)')" "edit false"
note_mode $id3 view
expect "stick_mode only applies after Stick, with stick_note" "$(json "$(open_note stick_mode=edit stick $id3)/ui.json" 'Boolean('$editor'.hidden)')" "true"
expect "stick_mode=view: a blank note still opens in Edit" "$(json "$(open_note stick_note=$id2 stick_mode=view stick '')/ui.json" 'Boolean('$editor'.hidden)')" "false"
finish=$(window_js launched meeting quick view >/dev/null; window_js stick meeting quick "stale")
expect "stick in View: nothing saved from the hidden editor, stick_mode view" "$(head -1 $notes/meeting.md) $(print -r -- $finish | json - d.finish.variables.stick_mode)" "# Team meeting view"
window_js quit meeting quick ""
window_js launched "$id3" quick edit >/dev/null; window_js toggle "$id3" quick "Sticky straight away" >/dev/null; window_js quit "$id3" quick ""
expect "stick: the view's mode carries over, not the sidecar's" "$(json $notes/.scratchnstick/$id3.json d.mode) $(json "$(open_note stick_note=$id3 stick_mode=edit stick '')/ui.json" 'Boolean('$editor'.hidden)')" "view false"

# Stick on a blank new note: the view's quit and the stick route run in either
# order, so quit leaves the note's sidecar (the look picked before Stick) and
# its sticky bundle to the sticky window.
there() { [[ -e $1 ]] && print there || print gone }
idb=$(basename "$(open_note new=1 quick '')" .alfredui)
window_js launched "$idb" quick edit
window_js colour "$idb" quick 3 >/dev/null
window_js stick "$idb" quick "" >/dev/null
expect "stick: marks the view's state" "$(json $cache/state/$idb.json d.stick)" "true"
window_js quit "$idb" quick ""
expect "stick on a blank new note, quit first: the sidecar stays, the view's state and bundle go" "$(json $notes/.scratchnstick/$idb.json d.colour) $(there $cache/state/$idb.json) $(there $cache/quick/$idb.alfredui)" "3 gone gone"
bundle=$(open_note stick_note=$idb stick_mode=edit stick '')
expect "stick on a blank new note: its sticky window has the colour picked in the view" "$(json $bundle/context.json d.colour)" "3"
window_js launched "$idb" sticky edit >/dev/null
window_js quit "$idb" sticky ""
expect "a sticky window closing on that note, still blank: sidecar, state and bundle gone" "$(there $notes/.scratchnstick/$idb.json) $(there $cache/state/$idb.json) $(there $bundle)" "gone gone gone"
idb=$(basename "$(open_note new=1 quick '')" .alfredui)
window_js launched "$idb" quick edit
window_js colour "$idb" quick 4 >/dev/null
window_js stick "$idb" quick "" >/dev/null
bundle=$(open_note stick_note=$idb stick_mode=edit stick '')
window_js quit "$idb" quick ""
expect "stick on a blank new note, the stick route first: quit leaves the sticky bundle and the sidecar" "$(there $bundle/ui.json) $(json $bundle/context.json d.colour) $(json $notes/.scratchnstick/$idb.json d.colour) $(there $cache/quick/$idb.alfredui)" "there 4 4 gone"
expect "stick on a blank new note, the stick route first: the sticky window's scripts run" "$(window_js launched "$idb" sticky edit 2>&1 >/dev/null)" ""
print -r -- '{"form":"quick","pid":1,"mode":"edit","stick":true}' > $cache/state/$idb.json
window_js quit "$idb" sticky ""
expect "quit with the other form's state marked stick: left alone" "$(json $cache/state/$idb.json d.form) $(there $bundle)" "quick there"
rm $cache/state/$idb.json
window_js launched "$idb" sticky edit >/dev/null
window_js quit "$idb" sticky ""
# With no state (the view's launched failed), stick can't mark it, and quit
# deletes the blank note; a quick view still leaves the sticky bundle.
idb=$(basename "$(open_note new=1 quick '')" .alfredui)
window_js stick "$idb" quick "" >/dev/null
bundle=$(open_note stick_note=$idb stick_mode=edit stick '')
window_js quit "$idb" quick ""
expect "stick with no state, the stick route first: quit removes only the quick bundle" "$(there $bundle/ui.json) $(there $cache/quick/$idb.alfredui)" "there gone"
window_js launched "$idb" sticky edit >/dev/null
window_js quit "$idb" sticky ""
expect "a sticky window closing on an empty note removes its bundle" "$(there $bundle)" "gone"

# launched in a quick view: the note as it is now, if it changed after its
# bundle was written.
bundle=$(open_note quick meeting)
expect "launched with the note unchanged: no action" "$(window_js launched meeting quick view)" ""
print -rn -- $'# Team meeting\n- Ship it today\n' > "$notes/meeting.md"
update=$(window_js launched meeting quick view)
expect "launched in View with the note changed: reloads the page with its text" "$(print -r -- $update | json - 'd.update.ids.web.src') $(page_text $bundle)" $'file://'$bundle$'/view.html?v=* # Team meeting\n- Ship it today'
window_js quit meeting quick ""
note_mode meeting edit
bundle=$(open_note quick meeting)
print -rn -- $'# Team meeting\n- Ship it now {var:x}\n' > "$notes/meeting.md"
update=$(window_js launched meeting quick edit)
expect "launched in Edit with the note changed: the editor gets its text, escaped" "$(print -r -- $update | json - 'Object.keys(d.update.ids).join(" ") + " " + d.update.ids.editor.text')" $'editor # Team meeting\n- Ship it now {'$wj'var:x}'
window_js quit meeting quick $'# Team meeting\n- Ship it now {'$wj'var:x}'
print -rn -- $'# Team meeting\n- Ship it today\n' > "$notes/meeting.md"

# quit with another form's state: a quick view that handed over to the note's
# sticky window leaves the note and the sticky window's state alone.
print -r -- '{"form":"sticky","pid":1,"mode":"edit"}' > $cache/state/meeting.json
plutil -replace sticky -bool YES $notes/.scratchnstick/meeting.json
window_js quit meeting quick "stale text"
expect "quit with the other form's state: no save, state kept, still sticky" "$(head -1 $notes/meeting.md) $(json $cache/state/meeting.json d.form) $(json $notes/.scratchnstick/meeting.json d.sticky)" "# Team meeting sticky true"
plutil -remove sticky $notes/.scratchnstick/meeting.json
rm $cache/state/meeting.json

window_js launched meeting quick edit >/dev/null
window_js quit meeting quick ""
expect "quit with an existing note emptied: deleted with its sidecar" "$(ls -A $notes | grep -c meeting || true) $(ls -A $notes/.scratchnstick | grep -c meeting || true)" "0 0"

# Ticking task boxes in View.
tasks=$'# Tasks\n- [ ] one\n- [x] two\n1. [ ] three\n> * [X] quoted\n  - [ ] nested\nnot a task\n'
print -rn -- $tasks > "$notes/tasks.md"
bundle=$(open_note stick tasks)
window_js launched tasks sticky view
line() { sed -n "$(( $1 + 1 ))p" $notes/tasks.md }
expect_exact "tick: ticks the line, prints nothing" "$(window_js tick tasks sticky 1 x) $(line 1)" " - [x] one"
expect_exact "tick: the page's note.js follows, so a reload shows it" "$(page_text $bundle | sed -n 2p)" "- [x] one"
expect_exact "untick" "$(window_js tick tasks sticky 2 o) $(line 2)" " - [ ] two"
expect_exact "tick a numbered task" "$(window_js tick tasks sticky 3 x) $(line 3)" " 1. [x] three"
expect_exact "untick a quoted task with [X]" "$(window_js tick tasks sticky 4 o) $(line 4)" " > * [ ] quoted"
expect_exact "tick a nested task" "$(window_js tick tasks sticky 5 x) $(line 5)" "   - [x] nested"
before=$(cat $notes/tasks.md)
update=$(window_js tick tasks sticky 6 x)
expect "tick a line that isn't a task: reloads the page, note unchanged" "$(print -r -- $update | json - d.update.ids.web.src) $([[ $(cat $notes/tasks.md) == $before ]] && print unchanged)" "file://$bundle/view.html?v=* unchanged"
update=$(window_js tick tasks sticky 1 x)
expect "tick a task that's already ticked: reloads the page" "$(print -r -- $update | json - d.update.ids.web.src) $(line 1)" "file://$bundle/view.html?v=* - \\[x\\] one"
print -rn -- $'# Tasks\n- [ ] one, changed elsewhere\n- [ ] two\n' > "$notes/tasks.md"
update=$(window_js tick tasks sticky 2 x)
expect "tick with the note changed under the page: reloads it, note unchanged" "$(print -r -- $update | json - d.update.ids.web.src) $(line 2) $(page_text $bundle | sed -n 2p)" "file://$bundle/view.html?v=* - \\[ \\] two - \\[ \\] one, changed elsewhere"
expect_exact "tick after that reload: ticks" "$(window_js tick tasks sticky 2 x) $(line 2)" " - [x] two"
expect "tick out of range: reloads the page" "$(window_js tick tasks sticky 99 x | json - 'd.update.ids.web.src')" "file://$bundle/view.html?v=*"
window_js toggle tasks sticky "" >/dev/null
expect_exact "tick in Edit: nothing" "$(window_js tick tasks sticky 1 x) $(line 1)" " - [ ] one, changed elsewhere"
window_js quit tasks sticky "$(cat $notes/tasks.md)"
expect_exact "tick with no state: nothing" "$(window_js tick tasks sticky 1 x) $(line 1)" " - [ ] one, changed elsewhere"

# changed.sh: the web view's changed event.
print -rn -- $'- [ ] a\n- [ ] b\n' > "$notes/tasks.md"
bundle=$(open_note stick tasks)
window_js launched tasks sticky view
url=$(fileurl() { osascript -l JavaScript -e 'ObjC.import("Foundation"); function run(argv) { return $.NSURL.fileURLWithPath(argv[0]).absoluteString.js; }' "$1" }; fileurl $bundle/view.html)
expect "changed: the page starting to load: nothing" "$(changed "$url" tasks sticky)" ""
expect "changed: a reload: nothing" "$(changed "$url?v=abc.def" tasks sticky)" ""
expect "changed: ready, quick: shows the web view at its opacity" "$(changed "$url?v=1#ready-0.8-1" tasks quick)" '{"update":{"ids":{"web":{"opacity":0.8}}}}'
expect_exact "changed: ready, quick, with the page's colour: the strip along the top too, in that colour at the same opacity" "$(changed "$url?v=1#ready-0.8-2e3236-1" tasks quick)" '{"update":{"ids":{"web":{"opacity":0.8},"titlestrip":{"background":"#2e3236","opacity":0.8}}}}'
expect_exact "changed: ready, sticky, with the page's colour: only the web view" "$(changed "$url#ready-1-fef49c-3" tasks sticky)" '{"update":{"ids":{"web":{"opacity":1}}}}'
expect "changed: ready with a colour that isn't one: nothing" "$(changed "$url#ready-1-2e323-1" tasks quick)$(changed "$url#ready-1-2E3236-1" tasks quick)$(changed "$url#ready-1-zz3236-1" tasks quick)" ""
expect "changed: ready, sticky: at full opacity" "$(changed "$url#ready-1-3" tasks sticky)" '{"update":{"ids":{"web":{"opacity":1}}}}'
expect "changed: ready with an opacity that isn't one: nothing" "$(changed "$url#ready-2-1" tasks sticky)$(changed "$url#ready-0.8" tasks sticky)$(changed "$url#ready-x-1" tasks sticky)" ""
window_js toggle tasks sticky "" >/dev/null
expect "changed: ready in Edit (a page that finished loading after a switch to Edit): nothing" "$(changed "$url?v=1#ready-1-1" tasks sticky)" ""
expect "changed: ready in Edit, but the state is another form's: shown" "$(changed "$url?v=1#ready-1-1" tasks quick)" '{"update":{"ids":{"web":{"opacity":1}}}}'
window_js toggle tasks sticky "$(cat $notes/tasks.md)" >/dev/null
expect "changed: ready with no state (a window opening in View): shown" "$(changed "$url#ready-0.8-1" palette quick)" '{"update":{"ids":{"web":{"opacity":0.8}}}}'
expect_exact "changed: a tick: ticks the note through window.js" "$(changed "$url?v=1#t-1-x-2" tasks sticky) $(line 1)" " - [x] b"
expect_exact "changed: a tick that doesn't parse: nothing" "$(changed "$url#t-0-q-2" tasks sticky)$(changed "$url#t--x-2" tasks sticky) $(line 0)" " - [ ] a"
expect "changed: another fragment: nothing" "$(changed "$url#t" tasks sticky)$(changed "$url#n-hello" tasks sticky)" ""
# A quick view's strip along the top goes back to Alfred's background in Edit.
print -rn -- $'Strip\n' > "$notes/strip.md"
open_note quick strip >/dev/null
window_js launched strip quick view
expect "toggle to Edit, quick: the strip along the top is cleared" "$(window_js toggle strip quick "" | json - 'JSON.stringify(d.update.ids.titlestrip)')" '{"opacity":0}'
expect "toggle to View, quick: the strip is left for the page's ready" "$(window_js toggle strip quick "Strip" | json - '"titlestrip" in d.update.ids')" "false"
window_js quit strip quick ""
window_js quit tasks sticky ""

# The page's renderer, with the vendored markdown-it in JXA. The task rule
# itself is tested in the repo's shared/test/note-tasks.sh.
render() {
  osascript -l JavaScript -e '
    ObjC.import("Foundation");
    const read = (path) => $.NSString.stringWithContentsOfFileEncodingError(path, $.NSUTF8StringEncoding, null).js;
    function run(argv) {
      (0, eval)(read(argv[0]));
      (0, eval)(read(argv[1]));
      (0, eval)(read(argv[2]));
      return noteMarkdown(markdownit, argv[4] ? JSON.parse(argv[4]) : undefined).render(argv[3]);
    }' "$workflow/vendor/markdown-it/markdown-it.umd.min.js" "$scripts/note-tasks.js" "$workflow/ui/view.js" "$@"
}
# Copy as Rich Text's rendering, without the clipboard.
rich=$(osascript -l JavaScript -e '
  ObjC.import("Foundation");
  function run(argv) {
    for (const file of ["lib.js", "note-files.js"])
      (0, eval)($.NSString.stringWithContentsOfFileEncodingError(`${argv[0]}/scripts/${file}`, $.NSUTF8StringEncoding, null).js);
    const { html, rtf } = noteRichText(argv[0], argv[1]);
    const text = $.NSString.alloc.initWithDataEncoding(rtf, $.NSUTF8StringEncoding).js;
    return [html.replace(/^.*<body>|<\/body>.*$/gs, "").replace(/\n/g, ""), text.startsWith("{\\rtf1"), ["Groceries", "milk", "eggs", "HYPERLINK"].every((w) => text.includes(w))].join(" | ");
  }' "$workflow" $'# Groceries\n\n- [ ] milk\n- [x] **eggs**\n\n[the shop](https://example.com)\n')
expect_exact "rich text: rendered as the page, tasks as ☐ and ☑, and RTF of it" "$rich" '<h1>Groceries</h1><ul><li class="task">☐ milk</li><li class="task done">☑ <strong>eggs</strong></li></ul><p><a href="https://example.com">the shop</a></p> | true | true'
expect_exact "renderer: task boxes, from note-tasks.js" "$(render $'- [ ] one\n- [x] two' | tr -d '\n')" '<ul><li class="task"><input type="checkbox" data-line="0">one</li><li class="task done"><input type="checkbox" data-line="1" checked>two</li></ul>'

# Addresses of links and images, resolved against the notes folder and home
# folder (noteResolvedAddress), one address per line of the output.
bases='{"folder":"file:///N%20F/","home":"file:///H/"}'
addresses() { render "$1" "${2-$bases}" | grep -oE '(src|href)="[^"]*"' | sed -E 's/^(src|href)="(.*)"$/\2/' }
expect_exact "addresses: relative paths are from the notes folder" "$(addresses $'![](a.png) ![](./b/c.png) ![](../d.png) ![](<e f.png>) ![](g%20h.png) [i](j.txt) [k](l/)')" $'file:///N%20F/a.png\nfile:///N%20F/./b/c.png\nfile:///N%20F/../d.png\nfile:///N%20F/e%20f.png\nfile:///N%20F/g%20h.png\nfile:///N%20F/j.txt\nfile:///N%20F/l/'
expect_exact "addresses: reference style and an image in a link, from the notes folder" "$(addresses $'![a][r] [![b](c.png)](d.png)\n\n[r]: e.png')" $'file:///N%20F/e.png\nfile:///N%20F/d.png\nfile:///N%20F/c.png'
expect_exact "addresses: ~/ is from the home folder" "$(addresses $'![](~/a.png) ![](<~/b c.png>) [d](~/e/)')" $'file:///H/a.png\nfile:///H/b%20c.png\nfile:///H/e/'
expect_exact "addresses: schemes, absolute paths and fragments are left alone" "$(addresses $'![](/a/b.png) ![](file:///c/d.png) ![](https://e.f/g.png) ![](data:image/png;base64,AA==) [h](mailto:i@j.k) [l](#m) <https://n.o/>')" $'/a/b.png\nfile:///c/d.png\nhttps://e.f/g.png\ndata:image/png;base64,AA==\nmailto:i@j.k\n#m\nhttps://n.o/'
expect_exact "addresses: javascript:, vbscript: and data: other than an image are still refused" "$(render $'[a](javascript:x()) [b](vbscript:y) [c](data:text/html,z) ![d](data:image/svg+xml,w)' "$bases" | tr -d '\n')" '<p>[a](javascript:x()) [b](vbscript:y) [c](data:text/html,z) ![d](data:image/svg+xml,w)</p>'
expect_exact "addresses: code isn't touched" "$(render $'`![](a.png)`' "$bases" | tr -d '\n')" '<p><code>![](a.png)</code></p>'
expect_exact "addresses: without bases, relative and ~/ are left alone, and file: is allowed" "$(addresses $'![](a.png) ![](~/b.png) ![](file:///c.png)' '')" $'a.png\n~/b.png\nfile:///c.png'
pagescript=$(osascript -l JavaScript -e '
  ObjC.import("Foundation");
  function run(argv) {
    (0, eval)($.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null).js);
    return [notePageScript("x", "#fff", 13, noteAddressBases("/tmp/a b")), notePageScript("x", "#fff", 13, noteAddressBases(""))].join("");
  }' "$scripts/lib.js" | grep NOTE_BASES)
expect_exact "note.js: the bases, percent-encoded and ending in /, or null without a folder" "$pagescript" $'window.NOTE_BASES = {"folder":"file:///tmp/a%20b/","home":"'"$(osascript -l JavaScript -e 'ObjC.import("Foundation"); $.NSURL.fileURLWithPathIsDirectory($.NSHomeDirectory(), true).absoluteString.js')"$'"};\nwindow.NOTE_BASES = null;'

# Drop-downs: the icon and colour pickers.
picker() { env alfred_workflow_cache=$cache "$scripts/picker.sh" "$@" }
# A drop-down's buttons (in a ui.json, or a replace action's picker), one per
# line: id | bordered | image | tooltip | accessibility label | the script's
# arguments (a sticky colour's tint update first).
buttons_of() { print -r -- '(function find(c) { if (c.id === "'$1'") return c; for (const x of c.components || []) { const f = find(x); if (f) return f; } })(d.window ? d.window.root : d.replace.ids.'${1%box}').components.flatMap(r => r.components).map(b => [b.id, b.bordered, '$image'(b), b.tooltip, b.accessibility.label, [].concat(b.events ? b.events[0].action : []).map(a => a.type === "json" ? a.src.update.ids.note.background : a.args.join(" ")).join(" | ")].join(" | ")).join("\n")' }
buttons=$(buttons_of iconpickerbox)
# The colour picker's swatches, one per line: id | its mark's background (or
# -) | bordered | symbol and font size | tint | tooltip | accessibility label |
# the script's arguments (a sticky colour's tint update first).
colours='(function find(c) { if (c.id === "colourpickerbox") return c; for (const x of c.components || []) { const f = find(x); if (f) return f; } })(d.window ? d.window.root : d.replace.ids.colourpicker).components.flatMap(r => r.components).map(m => { const b = m.components[0]; return [b.id, m.background || "-", b.bordered, b.image.type + " " + b.image.src + " " + b.font.size, b.contenttintcolour, b.tooltip, b.accessibility.label, [].concat(b.events[0].action).map(a => a.type === "json" ? a.src.update.ids.note.background : a.args.join(" ")).join(" | ")].join(" | "); }).join("\n")'
iconpickerv=$(byid iconpicker)
iconpickerbox=$(byid iconpickerbox)
colourpickerv=$(byid colourpicker)
colourpickerbox=$(byid colourpickerbox)
catcher=$(byid pickercatcher)
OPEN_ICON='{"update":{"ids":{"iconpicker":{"hidden":false},"colourpicker":{"hidden":true},"pickercatcher":{"hidden":false}}}}'
OPEN_COLOUR='{"update":{"ids":{"iconpicker":{"hidden":true},"colourpicker":{"hidden":false},"pickercatcher":{"hidden":false}}}}'
CLOSED='{"update":{"ids":{"iconpicker":{"hidden":true},"colourpicker":{"hidden":true},"pickercatcher":{"hidden":true}}}}'

# Colour.
print -rn -- $'Palette\n' > "$notes/palette.md"
colourbtn=$(byid colour)
ui=$(open_note quick palette)/ui.json
expect "quick: the colour button's swatch is the colour's control colour" "$(json $ui '('$colourbtn').contenttintcolour + " " + ('$colourbtn').image.src + " " + ('$colourbtn').font.size')" "#DBC503 circle.fill 16"
expect_exact "quick: the colour button is at the top of its box, 2 pt shorter, so its swatch is 1 pt higher" "$(json $ui 'JSON.stringify((function find(c) { if (c.id === "colourbox") return c; for (const x of c.components || []) { const f = find(x); if (f) return f; } })(d.window.root).constraints) + " " + JSON.stringify(('$colourbtn').constraints)')" '{"size":{"width":22,"height":22}} {"position":"topleft","insets":{"top":0,"left":0},"size":{"width":22,"height":20}}'
expect "quick: the colour button runs picker.sh toggle colour" "$(json $ui '[('$colourbtn').events[0].action.src].concat(('$colourbtn').events[0].action.args).join(" ")')" "$scripts/picker.sh toggle palette quick colour"
expect "the colour picker starts hidden, after the catcher and the icon picker, in the content stack" "$(json $ui '[('$colourpickerv').hidden, d.window.root.components[0].components.map(c => c.id).join(",")].join(" ")')" "true page,editor,pickercatcher,iconpicker,colourpicker"
expect "the colour picker: a box of one row, 8 pt in and 34 pt down, with its shadow around it" "$(json $ui '[JSON.stringify(('$colourpickerv').constraints), ('$colourpickerv').components.map(c => c.id).join(","), JSON.stringify(('$colourpickerbox').constraints), ('$colourpickerbox').components.length].join(" ")')" '{"position":"topleft","insets":{"top":26,"left":0},"size":{"width":188,"height":53}} colourpickershadow,colourpickerbox {"position":"topleft","insets":{"top":8,"left":8},"size":{"width":172,"height":37}} 1'
expect "the colour picker's shadow is an image its size, which exists" "$(json $ui 'JSON.stringify(('$colourpickerv').components[0].image.size) + " " + ('$colourpickerv').components[0].image.src') $(sips -g pixelWidth -g pixelHeight $workflow/icons/shadow-colour-picker.png | awk '/pixel/ {printf "%s ", $2}')" "{\"width\":188,\"height\":53} $workflow/icons/shadow-colour-picker.png 376 106 "
expect_exact "quick: the colour picker's swatches, borderless, the note's colour marked, each running window.js colour" "$(json $ui $colours)" $'colour-1 | unemphasizedSelectedContentBackgroundColor | false | symbol circle.fill 14 | #DBC503 | Yellow (⌘1) | Yellow | colour palette quick 1\ncolour-2 | - | false | symbol circle.fill 14 | #24D0E9 | Blue (⌘2) | Blue | colour palette quick 2\ncolour-3 | - | false | symbol circle.fill 14 | #51BB51 | Green (⌘3) | Green | colour palette quick 3\ncolour-4 | - | false | symbol circle.fill 14 | #F87F7F | Pink (⌘4) | Pink | colour palette quick 4\ncolour-5 | - | false | symbol circle.fill 14 | #7D9BEB | Purple (⌘5) | Purple | colour palette quick 5\ncolour-6 | - | false | symbol circle.fill 14 | #A8A8A8 | Grey (⌘6) | Grey | colour palette quick 6'
expect "the colour picker: each swatch and its mark 25 pt, the mark rounded" "$(json $ui '[...new Set(('$colourpickerbox').components.flatMap(r => r.components).map(m => [JSON.stringify(m.constraints.size), JSON.stringify(m.components[0].constraints.size), m.cornerradius].join(" ")))].join(", ")')" '{"width":25,"height":25} {"width":25,"height":25} 5'
expect "quick: ⌘2 runs window.js colour 2" "$(json $ui 'd.window.root.shortcuts.find(s => s.shortcut === "⌘2").action.args.join(" ")')" "colour palette quick 2"
ui=$(open_note stick palette)/ui.json
expect_exact "sticky: a colour's button updates the tint, then runs window.js" "$(json $ui $colours | sed -n 4p)" "colour-4 | - | false | symbol circle.fill 14 | #F87F7F | Pink (⌘4) | Pink | #FFC7C7 | colour palette sticky 4"
expect "sticky: ⌘6 updates the tint, then runs window.js" "$(json $ui 'd.window.root.shortcuts.find(s => s.shortcut === "⌘6").action.map(a => a.type === "json" ? a.src.update.ids.note.background : a.args.join(" ")).join(" | ")')" "#EEEEEE | colour palette sticky 6"
expect "default_colour sets a note's colour when it has none" "$(json "$(open_note default_colour=5 stick palette)/ui.json" 'd.window.root.background') $(json $cache/windows/palette.alfredui/context.json d.colour) $(page_note $cache/windows/palette.alfredui | json - d.NOTE_TINT)" "#B6CAFF 5 #B6CAFF"
expect "an unknown default_colour is slot 1 (yellow)" "$(json "$(open_note default_colour=orange stick palette)/ui.json" 'd.window.root.background')" "#FEF49C"
print -r -- '{"colour":3}' > $notes/.scratchnstick/palette.json
expect "a note's own colour wins over default_colour" "$(json "$(open_note default_colour=5 stick palette)/ui.json" 'd.window.root.background')" "#B2FFA1"
print -r -- '{"colour":"orange"}' > $notes/.scratchnstick/palette.json
expect "a note's unknown colour gets default_colour" "$(json "$(open_note default_colour=4 stick palette)/ui.json" 'd.window.root.background')" "#FFC7C7"
rm $notes/.scratchnstick/palette.json

bundle=$(open_note stick palette)
expect "colour with no state: nothing, and nothing recorded" "$(window_js colour palette sticky 2) $([[ -e $notes/.scratchnstick/palette.json ]] && json $notes/.scratchnstick/palette.json 'd.colour || "none"' || print none)" " none"
window_js launched palette sticky view
picker toggle palette sticky colour >/dev/null
action=$(window_js colour palette sticky 2)
expect "colour: recorded in the sidecar and the window's context" "$(json $notes/.scratchnstick/palette.json d.colour) $(json $bundle/context.json d.colour)" "2 2"
expect "colour: replaces the customise group and the colour picker, leaving the actions (and the mode) alone" "$(print -r -- $action | json - 'Object.keys(d.replace.ids).join(" ")')" "customise colourpicker"
expect "colour: the swatch shows the new colour, and the picker marks it, hidden" "$(print -r -- $action | json - '('$colourbtn').contenttintcolour + " " + d.replace.ids.colourpicker.hidden') $(print -r -- $action | json - $colours | grep '| unemphasizedSelectedContentBackgroundColor |' | cut -d'|' -f1)" "#24D0E9 true colour-2 "
expect "colour: closes the open picker" "$(print -r -- $action | json - '[d.update.ids.iconpicker.hidden, d.update.ids.pickercatcher.hidden].join(" ")') $([[ -e $cache/state/palette.picker ]] && print open || print closed)" "true true closed"
expect "colour, sticky in View: reloads the page with the new tint" "$(print -r -- $action | json - 'd.update.ids.web.src') $(page_note $bundle | json - d.NOTE_TINT)" "file://$bundle/view.html?v=* #ADF4FF"
window_js toggle palette sticky "" >/dev/null
expect "colour, sticky in Edit: no reload" "$(window_js colour palette sticky 3 | json - 'String(d.update.ids.web)')" "undefined"
window_js toggle palette sticky "Palette" >/dev/null
expect "the switch to View gives the page the new tint" "$(page_note $bundle | json - d.NOTE_TINT)" "#B2FFA1"
expect "the note's next window has its colour" "$(json "$(open_note quick palette)/ui.json" '('$colourbtn').contenttintcolour')" "#51BB51"
expect "colour: an unknown colour is an error" "$(window_js colour palette sticky 7 2>&1 >/dev/null | grep -c 'Unknown colour')" "1"
window_js quit palette sticky ""
window_js launched palette quick view
expect "colour, quick in View: no reload (the page has no tint)" "$(window_js colour palette quick 2 | json - 'String(d.update.ids.web)')" "undefined"
window_js quit palette quick ""
new=$(basename "$(open_note new=1 quick '')" .alfredui)
window_js launched "$new" quick edit
window_js colour "$new" quick 4 >/dev/null
expect "colour on a new note before it's saved: recorded" "$(json $notes/.scratchnstick/$new.json d.colour)" "4"
window_js quit "$new" quick ""
expect "a new note closed blank: its sidecar goes too" "$(ls -A $notes/.scratchnstick | grep -c $new || true)" "0"

# The palette from User Configuration (colour_1 to colour_6) reaches the
# window through its context, which its scripts use, as they don't get User
# Configuration.
print -rn -- $'Custom\n' > "$notes/custom.md"
bundle=$(open_note colour_2='Sea {var:x} #AADDCC' colour_3='Moss #B2FFA1 #336633' default_colour=3 stick custom)
expect_exact "a custom palette: the window's tint and swatch, and the picker's swatches and names, escaped" "$(json $bundle/ui.json 'd.window.root.background + " " + ('$colourbtn').contenttintcolour') |$(json $bundle/ui.json $colours | sed -n 2,3p | cut -d'|' -f5,6 | tr '\n' '|')" "#B2FFA1 #336633 | #6BC7A8 | Sea {⁠var:x} (⌘2) | #336633 | Moss (⌘3) |"
expect_exact "a custom palette: in the context" "$(json $bundle/context.json 'd.palette.slice(1, 3).map(c => [c.slot, c.label, c.tint, c.control].join(" ")).join(", ")')" "2 Sea {var:x} #AADDCC #6BC7A8, 3 Moss #B2FFA1 #336633"
window_js launched custom sticky edit
action=$(window_js colour custom sticky 2)
expect "a custom palette: window.js colour takes the slot's colours from the window's context" "$(print -r -- $action | json - '('$colourbtn').contenttintcolour') $(json $notes/.scratchnstick/custom.json d.colour)" "#6BC7A8 2"
window_js quit custom sticky "Custom"
expect "a palette that can't be read: open.js opens nothing" "$(open_note colour_4='Pink' stick custom) $(open_note colour_4='Pink' new=1 stick 'Some text')" " "

# Font size.
print -rn -- $'Sizes\n' > "$notes/sizes.md"
sizebtn=$(byid fontsize)
# The Font size menu (in a ui.json, or a replace action's customise group), one
# item per line: text | state | the script's arguments, or "-" for a separator.
sizemenu='('$sizebtn').events[0].action.src.popupmenu.menu.map(i => i.type === "separator" ? "-" : [i.text, i.state, i.action.args.join(" ")].join(" | ")).join("\n")'
# The ✓ items of the Font size menu.
sizeticked='('$sizebtn').events[0].action.src.popupmenu.menu.filter(i => i.state === "on").map(i => i.text).join(",")'
ui=$(open_note quick sizes)/ui.json
expect_exact "the Font size button: after the colour and icon, a button icon, with its tooltip" "$(json $ui '[('$customise').components.map(c => c.id).join(","), '$image'('$sizebtn'), ('$sizebtn').bordered, ('$sizebtn').tooltip, ('$sizebtn').accessibility.label].join(" | ")')" "colourbox,icon,fontsize | icons/lucide/text-size-light.svg 19x19 | false | Font size (⌘+, ⌘−) | Font size"
expect "the Font size button pops up its menu" "$(json $ui '[('$sizebtn').events[0].triggers, ('$sizebtn').events[0].action.type, ('$sizebtn').events[0].action.src.popupmenu.src].join(" ")')" "actioned json fontsize"
expect_exact "the Font size menu: Default (the setting) ticked, then the sizes" "$(json $ui $sizemenu | head -4)" $'Default (14 pt) | on | fontsize sizes quick default\n-\n10 pt | off | fontsize sizes quick 10\n11 pt | off | fontsize sizes quick 11'
expect_exact "the Font size menu: the default size is ticked too" "$(json $ui $sizeticked)" "Default (14 pt),14 pt"
expect_exact "the Font size menu: every size in NOTE_FONT_SIZES" "$(json $ui $sizemenu | tail -n +3 | cut -d' ' -f1 | tr '\n' ' ')" "10 11 12 13 14 16 18 20 24 28 32 36 48 64 72 96 "
expect "the menu's items run window.js" "$(json $ui '('$sizebtn').events[0].action.src.popupmenu.menu[0].action.src')" "$scripts/window.js"
expect_exact "the font size shortcuts" "$(json $ui 'd.window.root.shortcuts.filter(s => /[=+0-]$/.test(s.shortcut)).map(s => s.shortcut + " " + s.action.args.join(" ")).join(", ")')" "⌘= fontsize sizes quick bigger, ⇧⌘= fontsize sizes quick bigger, ⌘+ fontsize sizes quick bigger, ⌘- fontsize sizes quick smaller, ⌘0 fontsize sizes quick default"
expect_exact "Default shows the font_size setting" "$(json "$(open_note font_size=17 quick sizes)/ui.json" $sizeticked)" "Default (17 pt)"
print -r -- '{"fontSize":24}' > $notes/.scratchnstick/sizes.json
bundle=$(open_note font_size=17 stick sizes)
expect "a note's own size: the editor, the page, the context, and ✓ on it" "$(json $bundle/ui.json ''$editor'.font.size') $(page_note $bundle | json - d.NOTE_FONT_SIZE) $(json $bundle/context.json '[d.ownFontSize, d.defaultFontSize].join(" ")') $(json $bundle/ui.json $sizeticked)" "24 24 24 17 24 pt"
print -r -- '{"fontSize":500}' > $notes/.scratchnstick/sizes.json
expect "a note's own size past the list is brought within it" "$(json "$(open_note stick sizes)/context.json" d.ownFontSize)" "96"
print -r -- '{"fontSize":"big"}' > $notes/.scratchnstick/sizes.json
expect "a note's own size that isn't a number: the default" "$(json "$(open_note font_size=15 stick sizes)/ui.json" ''$editor'.font.size')" "15"
rm $notes/.scratchnstick/sizes.json

bundle=$(open_note stick sizes)
expect "fontsize with no state: nothing, and nothing recorded" "$(window_js fontsize sizes sticky 24) $([[ -e $notes/.scratchnstick/sizes.json ]] && json $notes/.scratchnstick/sizes.json 'd.fontSize || "none"' || print none)" " none"
window_js launched sizes sticky view
picker toggle sizes sticky colour >/dev/null
action=$(window_js fontsize sizes sticky 24)
expect "fontsize: recorded in the sidecar and the window's context" "$(json $notes/.scratchnstick/sizes.json d.fontSize) $(json $bundle/context.json d.ownFontSize)" "24 24"
expect "fontsize: replaces the customise group, whose menu ticks the size" "$(print -r -- $action | json - 'Object.keys(d.replace.ids).join(" ")') $(print -r -- $action | json - $sizeticked)" "customise 24 pt"
expect "fontsize: updates the editor's font, keeping it monospaced" "$(print -r -- $action | json - 'JSON.stringify(d.update.ids.editor)')" '{"font":{"size":24,"monospaced":true}}'
expect "fontsize: closes the open picker" "$(print -r -- $action | json - '[d.update.ids.colourpicker.hidden, d.update.ids.pickercatcher.hidden].join(" ")') $([[ -e $cache/state/sizes.picker ]] && print open || print closed)" "true true closed"
expect "fontsize in View: reloads the page at the new size" "$(print -r -- $action | json - 'd.update.ids.web.src') $(page_note $bundle | json - d.NOTE_FONT_SIZE) $(page_text $bundle)" "file://$bundle/view.html?v=* 24 Sizes"
expect "fontsize bigger: the next size in the list" "$(window_js fontsize sizes sticky bigger | json - d.update.ids.editor.font.size) $(json $notes/.scratchnstick/sizes.json d.fontSize)" "28 28"
expect "fontsize smaller: the one before" "$(window_js fontsize sizes sticky smaller | json - d.update.ids.editor.font.size)" "24"
window_js fontsize sizes sticky 96 >/dev/null
expect "fontsize bigger at the largest size: nothing" "$(window_js fontsize sizes sticky bigger) $(json $notes/.scratchnstick/sizes.json d.fontSize)" " 96"
action=$(window_js fontsize sizes sticky default)
expect_exact "fontsize default: no size of its own, so the setting's, with ✓ on Default" "$(json $notes/.scratchnstick/sizes.json 'String(d.fontSize)') $(json $bundle/context.json 'String(d.ownFontSize)') $(print -r -- $action | json - d.update.ids.editor.font.size) $(print -r -- $action | json - $sizeticked)" "undefined null 14 Default (14 pt),14 pt"
expect "fontsize default again: nothing" "$(window_js fontsize sizes sticky default)" ""
expect "fontsize smaller from the default: the size below it" "$(window_js fontsize sizes sticky smaller | json - d.update.ids.editor.font.size)" "13"
window_js toggle sizes sticky "" >/dev/null
expect "fontsize in Edit: no reload" "$(window_js fontsize sizes sticky 18 | json - '[d.update.ids.editor.font.size, String(d.update.ids.web)].join(" ")')" "18 undefined"
window_js toggle sizes sticky $'Sizes\n' >/dev/null
expect "the switch to View gives the page the new size" "$(page_note $bundle | json - d.NOTE_FONT_SIZE)" "18"
expect "the note's next window has its size" "$(json "$(open_note quick sizes)/ui.json" ''$editor'.font.size')" "18"
expect "fontsize: an unknown size is an error" "$(window_js fontsize sizes sticky huge 2>&1 >/dev/null | grep -c 'Unknown font size')" "1"
window_js quit sizes sticky ""

# Icons.
print -rn -- $'Icons\n' > "$notes/icons.md"
iconbtn=$(byid icon)
ui=$(open_note quick icons)/ui.json
expect_exact "no icon: the icon button is the placeholder button icon, after the colour button" "$(json $ui ''$image'('$iconbtn') + " " + ('$iconbtn').tooltip + " " + ('$customise').components.map(c => c.id).join(",")')" "icons/lucide/square-dashed-plus-light.svg 18x18 Icon (⌘I) colourbox,icon,fontsize"
expect_exact "the actions are button icons too: Edit (the note opens in View), and Stick to the desktop" "$(json $ui '['$actions'.components.map(b => '$image'(b))].join(", ")')" "icons/lucide/pencil-light.svg 18x18,icons/lucide/sticky-note-plus-light.svg 18x18"
expect_exact "every button in the top row is a 22 pt box, so the groups' heights don't change" "$(json $ui '[...new Set(['$customise', '$actions'].flatMap(g => g.components).map(b => JSON.stringify(b.constraints)))].join(" ")')" '{"size":{"width":22,"height":22}}'
note_mode icons edit
expect_exact "the eye is drawn larger than the other button icons, as it looks small" "$(json "$(open_note stick icons)/ui.json" ''$image'(('$actions').components[0])')" "icons/lucide/eye-light.svg 20x20"
note_mode icons view
expect "the icon button and ⌘I run picker.sh toggle icon" "$(json $ui '[('$iconbtn').events[0].action.src].concat(('$iconbtn').events[0].action.args, d.window.root.shortcuts.find(s => s.shortcut === "⌘I").action.args).join(" ")')" "$scripts/picker.sh toggle icons quick icon toggle icons quick icon"
expect "the catcher: hidden, filling the window, a mouse-down running picker.sh close" "$(json $ui '[('$catcher').hidden, ('$catcher').constraints.stretch, ('$catcher').events[0].triggers, ('$catcher').events[0].action.src].concat(('$catcher').events[0].action.args).join(" ")')" "true both mousedown $scripts/picker.sh close icons quick"
expect "the icon picker: a box, 8 pt in and 34 pt down, with its shadow around it" "$(json $ui '[('$iconpickerv').hidden, JSON.stringify(('$iconpickerv').constraints), ('$iconpickerv').components.map(c => c.id).join(","), JSON.stringify(('$iconpickerbox').constraints)].join(" ")')" 'true {"position":"topleft","insets":{"top":26,"left":0},"size":{"width":330,"height":194}} iconpickershadow,iconpickerbox {"position":"topleft","insets":{"top":8,"left":8},"size":{"width":314,"height":178}}'
expect "the drop-down's box: the window's background, rounded, with a hairline border" "$(json $ui '[('$iconpickerbox').background, ('$iconpickerbox').cornerradius, JSON.stringify(('$iconpickerbox').border)].join(" ")')" 'windowBackgroundColor 10 {"width":1,"colour":"separatorColor"}'
expect "the icon picker's shadow is an image its size, which exists" "$(json $ui 'JSON.stringify(('$iconpickerv').components[0].image.size) + " " + ('$iconpickerv').components[0].image.src') $(sips -g pixelWidth -g pixelHeight $workflow/icons/shadow-icon-picker.png | awk '/pixel/ {printf "%s ", $2}')" "{\"width\":330,\"height\":194} $workflow/icons/shadow-icon-picker.png 660 388 "
expect "the drop-downs' buttons have a fixed size, so their boxes' are known: 30 pt in the icon picker, 25 pt in the colour picker" "$(json $ui '[('$iconpickerbox'), ('$colourpickerbox')].map(x => [...new Set(x.components.flatMap(r => r.components).map(b => JSON.stringify(b.constraints.size)))].join(",")).join(" ")')" '{"width":30,"height":30} {"width":25,"height":25}'
expect "the icon picker: None and the 44 icons, in five rows of 9" "$(json $ui '('$iconpickerbox').components.map(r => r.components.length).join(" ")')" "9 9 9 9 9"
expect_exact "the icon picker: None first, bordered for a note without an icon" "$(json $ui $buttons | head -1)" "icon-none | true | icons/lucide/square-dashed-light.svg 22x22 | No icon | No icon | icon icons quick none"
expect_exact "the icon picker: an icon's button icon, light without a theme, at 22 pt" "$(json $ui $buttons | sed -n 2p)" "icon-sticky-note | false | icons/lucide/sticky-note-light.svg 22x22 | Note | Note | icon icons quick sticky-note"
expect_exact "the icon picker: the icons in order, none of them bordered" "$(json $ui $buttons | tail -n +2 | cut -d'|' -f1,2 | tr -d ' ' | tr '\n' ' ')" "icon-sticky-note|false icon-list-todo|false icon-lightbulb|false icon-question-mark|false icon-triangle-exclamation-point|false icon-briefcase|false icon-building-2|false icon-laptop|false icon-calendar|false icon-alarm-clock|false icon-sun|false icon-moon|false icon-phone|false icon-mail|false icon-message-circle|false icon-user-group|false icon-person-standing|false icon-house|false icon-utensils|false icon-coffee|false icon-shopping-cart|false icon-circle-dollar-sign|false icon-gift|false icon-paw-print|false icon-sprout|false icon-wrench|false icon-graduation-cap|false icon-book-open|false icon-link|false icon-music|false icon-camera|false icon-gamepad-2|false icon-stethoscope|false icon-activity|false icon-volleyball|false icon-plane|false icon-car|false icon-bike|false icon-sailboat|false icon-parasol|false icon-tent-tree|false icon-heart|false icon-star|false icon-flag|false "
expect "every file the window names exists" "$(missing_files $ui)" ""
expect "a sticky window's app icon is Scratch'n'Stick's" "$(json "$(open_note stick icons)/ui.json" d.iconpath)" "$workflow/ui/appicon.png"

# The quick view's button icons follow the appearance Alfred gives its window: a
# theme's own appearanceMode, or else its background colour. Sticky windows are
# always light.
mkdir -p $tmp/prefs/themes/light2dark $tmp/prefs/themes/dark2light $tmp/prefs/themes/plain
print -r -- '{"alfredtheme":{"appearanceMode":2,"window":{"color":"#FFFFFF0A"}}}' > $tmp/prefs/themes/light2dark/theme.json
print -r -- '{"alfredtheme":{"appearanceMode":1,"window":{"color":"#101010FF"}}}' > $tmp/prefs/themes/dark2light/theme.json
print -r -- '{"alfredtheme":{"window":{"color":"#101010FF"}}}' > $tmp/prefs/themes/plain/theme.json
appearance_of() { json "$(open_note "$@" quick icons)/context.json" d.appearance }
expect "button icons: a dark theme colour" "$(appearance_of alfred_theme_background='rgba(16,16,16,1.00)')" "dark"
expect "button icons: a light theme colour" "$(appearance_of alfred_theme_background='rgba(237,237,237,1.00)')" "light"
expect "button icons: a theme's appearanceMode 2 wins over a light colour" "$(appearance_of alfred_preferences=$tmp/prefs alfred_theme=light2dark alfred_theme_background='rgba(255,255,255,0.04)')" "dark"
expect "button icons: a theme's appearanceMode 1 wins over a dark colour" "$(appearance_of alfred_preferences=$tmp/prefs alfred_theme=dark2light alfred_theme_background='rgba(16,16,16,1.00)')" "light"
expect "button icons: a theme without one goes by its colour" "$(appearance_of alfred_preferences=$tmp/prefs alfred_theme=plain alfred_theme_background='rgba(16,16,16,1.00)')" "dark"
expect "button icons: a missing theme goes by its colour" "$(appearance_of alfred_preferences=$tmp/prefs alfred_theme=gone alfred_theme_background='rgba(16,16,16,1.00)')" "dark"
expect "button icons: the dark button icons in a dark quick view's picker" "$(json $cache/quick/icons.alfredui/ui.json $buttons | sed -n 2p | cut -d'|' -f3)" " icons/lucide/sticky-note-dark.svg 22x22 "
expect "key hints: the buttons' grey for a dark quick view" "$(json $cache/quick/icons.alfredui/ui.json '('$keyhints').components.map(l => l.colour + " " + l.opacity).join(", ")')" "#FFFFFF 0.549, #FFFFFF 0.549, #FFFFFF 0.549"
expect "button icons: a sticky window's are light, whatever the theme" "$(json "$(open_note alfred_theme_background='rgba(16,16,16,1.00)' stick icons)/context.json" d.appearance)" "light"

# Opening and closing the drop-downs, and choosing an icon.
bundle=$cache/windows/icons.alfredui
expect "picker with no state: nothing; Esc closes the window" "$(picker toggle icons sticky icon)|$(picker close icons sticky)|$(picker escape icons sticky)" '||{"finish":{}}'
expect "icon with no state: nothing, and nothing recorded" "$(window_js icon icons sticky star) $([[ -e $notes/.scratchnstick/icons.json ]] && json $notes/.scratchnstick/icons.json 'd.icon || "none"' || print none)" " none"
window_js launched icons sticky edit
expect_exact "toggle icon: shows the icon picker and the catcher" "$(picker toggle icons sticky icon) $(<$cache/state/icons.picker)" "$OPEN_ICON icon"
expect_exact "toggle colour with the icon picker open: switches to the colour picker" "$(picker toggle icons sticky colour) $(<$cache/state/icons.picker)" "$OPEN_COLOUR colour"
expect_exact "toggle colour again: closes it" "$(picker toggle icons sticky colour) $([[ -e $cache/state/icons.picker ]] && print open || print closed)" "$CLOSED closed"
picker toggle icons sticky icon >/dev/null
expect_exact "a click elsewhere (the catcher): closes the open picker" "$(picker close icons sticky) $([[ -e $cache/state/icons.picker ]] && print open || print closed)" "$CLOSED closed"
expect_exact "a click elsewhere with none open: nothing" "$(picker close icons sticky)" ""
picker toggle icons sticky icon >/dev/null
expect_exact "Esc with a picker open: closes it, not the window" "$(picker escape icons sticky)" "$CLOSED"
expect_exact "Esc with none open: closes the window" "$(picker escape icons sticky)" '{"finish":{}}'
expect "picker with another form's state: nothing" "$(picker toggle icons quick icon)" ""
expect "picker toggle without a picker's name: an error" "$(picker toggle icons sticky || print failed $?)" "failed 1"
picker toggle icons sticky icon >/dev/null
action=$(window_js icon icons sticky shopping-cart)
expect "icon: every file the replace names exists" "$(print -r -- $action | missing_files -)" ""
expect "icon: recorded in the sidecar and the window's context" "$(json $notes/.scratchnstick/icons.json d.icon) $(json $bundle/context.json d.icon)" "shopping-cart shopping-cart"
expect "icon: replaces the customise group and the icon picker, and hides the rest" "$(print -r -- $action | json - 'Object.keys(d.replace.ids).join(" ") + " " + JSON.stringify(d.update.ids)')" 'customise iconpicker {"colourpicker":{"hidden":true},"pickercatcher":{"hidden":true}}'
expect "icon: the icon button shows its button icon, light in a sticky window" "$(print -r -- $action | json - ''$image'('$iconbtn')')" "icons/lucide/shopping-cart-light.svg 18x18"
expect "icon: the icon picker marks it, and comes back hidden" "$(print -r -- $action | json - 'd.replace.ids.iconpicker.hidden') $(print -r -- $action | json - $buttons | grep '| true |' | cut -d'|' -f1)" "true icon-shopping-cart "
expect "icon: the picker closed in the state" "$([[ -e $cache/state/icons.picker ]] && print open || print closed)" "closed"
expect "icon: the window's actions make no badge" "$(ls $cache/icons 2>/dev/null | grep -c badge-shopping-cart || true)" "0"
expect "icon: the next sticky window's app icon is Scratch'n'Stick's, though the note has an icon, and sticking it makes no badge" "$(json "$(open_note stick icons)/ui.json" d.iconpath) $(ls $cache/icons 2>/dev/null | grep -c badge-shopping-cart || true)" "$workflow/ui/appicon.png 0"
expect "icon: the next window's icon button and picker show it" "$(json $bundle/ui.json ''$image'('$iconbtn')') $(json $bundle/ui.json $buttons | grep -c 'icon-shopping-cart | true')" "icons/lucide/shopping-cart-light.svg 18x18 1"
expect "every file the sticky window names exists" "$(missing_files $bundle/ui.json)" ""
expect "colour: the customise group keeps the icon" "$(window_js colour icons sticky 3 | json - ''$image'('$iconbtn')')" "icons/lucide/shopping-cart-light.svg 18x18"
expect "colour: makes no badge in the new colour" "$(ls $cache/icons | grep -c 'badge-shopping-cart-B2FFA1' || true)" "0"
expect "icon: an unknown icon is an error, and nothing changes" "$(window_js icon icons sticky rocket 2>&1 >/dev/null | grep -c 'Unknown icon') $(json $notes/.scratchnstick/icons.json d.icon)" "1 shopping-cart"
# In View, as in Edit.
window_js toggle icons sticky "Icons" >/dev/null
expect_exact "toggle icon in View: shows it, leaving the page as it is" "$(picker toggle icons sticky icon)" "$OPEN_ICON"
action=$(window_js icon icons sticky none)
expect "icon none: removes the key, keeping the others" "$(json $notes/.scratchnstick/icons.json '[String(d.icon), "icon" in d, d.colour].join(" ")') $(json $bundle/context.json 'String(d.icon)')" "undefined false 3 null"
expect "icon none: the placeholder, and None marked" "$(print -r -- $action | json - ''$image'('$iconbtn')') $(print -r -- $action | json - $buttons | head -1 | cut -d'|' -f2)" "icons/lucide/square-dashed-plus-light.svg 18x18  true "
picker toggle icons sticky colour >/dev/null
expect "the Edit / View switch closes the open picker" "$(window_js toggle icons sticky "" | json - '[d.update.ids.iconpicker.hidden, d.update.ids.colourpicker.hidden, d.update.ids.pickercatcher.hidden].join(" ")') $([[ -e $cache/state/icons.picker ]] && print open || print closed)" "true true true closed"
expect "a switch with none open leaves them alone" "$(window_js toggle icons sticky "Icons" | json - 'String(d.update.ids.pickercatcher)')" "undefined"
picker toggle icons sticky icon >/dev/null
window_js quit icons sticky ""
expect "quit removes the picker file" "$([[ -e $cache/state/icons.picker ]] && print open || print closed)" "closed"
print -rn -- icon > $cache/state/icons.picker
window_js launched icons quick view >/dev/null
expect "launched clears a picker left open (a killed window)" "$([[ -e $cache/state/icons.picker ]] && print open || print closed)" "closed"
expect_exact "toggle in a quick view" "$(picker toggle icons quick icon)" "$OPEN_ICON"
window_js quit icons quick ""
new=$(basename "$(open_note new=1 quick '')" .alfredui)
window_js launched "$new" quick edit
window_js icon "$new" quick heart >/dev/null
expect "icon on a new note before it's saved: recorded" "$(json $notes/.scratchnstick/$new.json d.icon)" "heart"
window_js quit "$new" quick ""
expect "a new note with an icon closed blank: its sidecar goes too" "$(ls -A $notes/.scratchnstick | grep -c $new || true)" "0"

# macOS 12 can't read the button icons and badges (SVGs), so its windows have
# no note icons: no icon button, icon picker or ⌘I, and the actions as SF
# Symbols. A note's icon stays in its sidecar.
print -r -- '{"icon":"heart"}' > $notes/.scratchnstick/icons.json
bundle=$(open_note scratchnstick_macos_version=12 quick icons)
ui=$bundle/ui.json
expect "macOS 12: no icon button or icon picker; the colour picker and the catcher stay" "$(json $ui $ids)" "note:view content:view page:view web:webkitview editor:textarea pickercatcher:view colourpicker:view colourpickershadow:imageview colourpickerbox:view colourmark-1:view colour-1:button * keyhints:view modehint:label hintseparator:label actionshint:label conflictbar:view conflictbarheight:view conflicttext:view conflicttitle:label conflictdetail:label conflictbuttons:view conflictfirst:button conflictsecond:button menuanchor:view titlestrip:view titlestripheight:view customise:view colourbox:view colour:button fontsize:button actions:view toggle:button stick:button menubutton:view menu:button"
expect "macOS 12: no ⌘I" "$(json $ui 'd.window.root.shortcuts.map(s => s.shortcut).join(" ")')" "⌘↩ ⌘D ⌘⌫ ⌘K ⌘1 ⌘2 ⌘3 ⌘4 ⌘5 ⌘6 ⌘= ⇧⌘= ⌘+ ⌘- ⌘0"
expect_exact "macOS 12: the actions and the Font size button are SF Symbols" "$(json $ui '['$actions'.components.map(b => '$image'(b)), '$image'('$sizebtn')].join(", ")')" "symbol pencil,symbol note.text.badge.plus, symbol textformat.size"
expect "macOS 12: the context says so, without the note's icon" "$(json $bundle/context.json '[d.icons, d.icon].join(" ")')" "false "
expect "macOS 12: no SVG at all, and every file it names exists" "$(grep -c '\.svg' $ui || true) $(missing_files $ui)" "0 "
bundle=$(open_note scratchnstick_macos_version=12 stick icons)
ui=$bundle/ui.json
expect_exact "macOS 12, sticky: the close button is an SF Symbol" "$(json $ui ''$image'('$closebtn')')" "symbol xmark.circle.fill"
window_js launched icons sticky view
action=$(window_js colour icons sticky 2)
expect "macOS 12: a colour change gives no icon button, and keeps the icon in the sidecar" "$(print -r -- $action | json - '('$customise').components.map(c => c.id).join(",")') $(json $notes/.scratchnstick/icons.json '[d.icon, d.colour].join(" ")')" "colourbox,fontsize heart 2"
expect "macOS 12: switching to Edit gives the symbol" "$(window_js toggle icons sticky "" | json - '[d.update.ids.toggle.image.type, d.update.ids.toggle.image.src].join(" ")')" "symbol eye"
expect_exact "macOS 12: picker.sh still opens the colour picker" "$(picker toggle icons sticky colour)" "$OPEN_COLOUR"
window_js quit icons sticky $'Icons\n'
rm $notes/.scratchnstick/icons.json

# The key a sticky window's saved frame is under, which sweepStickyBundles
# matches. Where a window goes back to is tested by the repo's
# shared/test/place-window.sh.
positions() {
  osascript -l JavaScript -e '
    ObjC.import("Foundation");
    function run(argv) {
      (0, eval)($.NSString.stringWithContentsOfFileEncodingError(argv[0], $.NSUTF8StringEncoding, null).js);
      return new Function(`return (${argv[1]});`)();
    }' "$scripts/lib.js" "$1"
}
expect_exact "positions: the key is the bundle name and the SHA-1 of its path" "$(positions 'stickyWindowFrameKey("/Users/x/windows/20261126-084443.alfredui")')" "NSWindow Frame 20261126-084443-$(print -rn -- /Users/x/windows/20261126-084443.alfredui | shasum -a 1 | cut -d' ' -f1)"
expect_exact "positions: the path is hashed standardised, as Alfred UI hashes it" "$(positions 'stickyWindowFrameKey("'${cache:A}'/../cache") === stickyWindowFrameKey("'${${cache:A}#/private}'")')" "true"

# Changes made elsewhere: a save checks that the note hasn't changed since the
# window last loaded or saved it, and shows a bar asking what to do if it has;
# a sticky window gets a pulse that follows the file, but only while
# Checklister is installed (looked for in a scratch Alfred preferences
# folder). Files are changed as SnS and Checklister change them, replaced
# whole. scratchnstick_input_seconds stands in for the time since the last key
# press or click.
prefs=$tmp/prefs
mkdir -p $prefs/workflows/other $prefs/workflows/checklister
print -r -- '<plist><dict><key>bundleid</key><string>com.example.other</string></dict></plist>' > $prefs/workflows/other/info.plist
replace_file() { print -rn -- "$2" > $notes/.replacing && mv -f $notes/.replacing $notes/$1.md }
pulse() { env alfred_workflow_cache=$cache "$@" $scripts/pulse.sh changes sticky }
bar_summary='[d.replace.ids.conflictbar.hidden, d.replace.ids.conflictbar.components[1].components.map(l => l.text + (l.tooltip ? " (" + l.tooltip + ")" : "")).join(" "), d.replace.ids.conflictbar.components[2].components.map(b => b.text + ": " + [b.events[0].action.src].concat(b.events[0].action.args).join(" ")).join(", "), d.update.ids.editor.constraints.insets.bottom].join(" | ")'
v1=$'# Changes\n- [ ] one'
replace_file changes $v1
bundle=$(open_note alfred_preferences=$prefs stick changes)
expect "no Checklister: no pulse, and nothing recorded for one" "$(json $bundle/ui.json '"pulse" in d') $(json $bundle/context.json d.pulse) $([[ -e $cache/state/changes.disk ]] && print disk || print none)" "false false none"
expect "no Checklister, PULSE_ACTIVE=true: the pulse anyway" "$(json $(open_note alfred_preferences=$prefs PULSE_ACTIVE=true stick changes)/ui.json '"pulse" in d')" "true"
expect "…PULSE_ACTIVE=yes isn't true or false, so the usual rule: none" "$(json $(open_note alfred_preferences=$prefs PULSE_ACTIVE=yes stick changes)/ui.json '"pulse" in d')" "false"
print -r -- '<plist><dict><key>bundleid</key><string>net.smithnz.carl.checklister</string></dict></plist>' > $prefs/workflows/checklister/info.plist
expect "Checklister installed, PULSE_ACTIVE=false: no pulse" "$(json $(open_note alfred_preferences=$prefs PULSE_ACTIVE=false stick changes)/ui.json '"pulse" in d')" "false"
bundle=$(open_note alfred_preferences=$prefs stick changes)
expect "Checklister installed, enabled or not: the sticky window's pulse runs pulse.sh with its ID every 5 s" "$(json $bundle/ui.json '[d.pulse.src, d.pulse.args.join(" "), d.pulse.interval, d.pulse.intervalmode].join(" ")') $(json $bundle/context.json d.pulse)" "$scripts/pulse.sh changes sticky 5 delay true"
expect "…and the file's signature is recorded" "$(cat $cache/state/changes.disk)" "*:*:* $notes/changes.md"
expect "…the context has the hash of the text it opened with" "$(json $bundle/context.json 'typeof d.textHash')" "string"
expect "Checklister installed: a quick view has no pulse" "$(json $(open_note alfred_preferences=$prefs quick changes)/ui.json '"pulse" in d')" "false"
window_js launched changes sticky edit >/dev/null

# Marking a note as a checklist from the actions menu: the item follows
# Checklister's state.json, beside SnS's data folder, or the note's task
# boxes, and shows only while Checklister is installed and enabled.
checklister_state=$tmp/alfred-data/net.smithnz.carl.checklister/state.json
mkdir -p ${checklister_state:h}
checklister_plist=$(<$prefs/workflows/checklister/info.plist)
window_with_prefs() { env alfred_workflow_cache=$cache alfred_preferences=$prefs alfred_workflow_data=$tmp/alfred-data/net.smithnz.carl.scratchnstick "$scripts/window.js" "$@" }
checklist_menu() { window_with_prefs menu changes sticky "$1" | json - $menu_items }
menu_around='Collapse | Preview (⌘↩) | Close (⌘W) | Close and Unstick (⇧⌘W) | — | '
menu_rest='Move to Trash (⌘⌫) | — | Share… | Copy as Rich Text | Copy as Markdown Text'
expect_exact "checklist menu: a task box and no mark: Not a Checklist, in a group of its own" "$(checklist_menu $v1)" "${menu_around}Not a Checklist | — | $menu_rest"
expect_exact "checklist menu: its action runs window.js checklist off" "$(window_with_prefs menu changes sticky $v1 | json - 'd.popupmenu.menu[5].action.args.join(",")')" "checklist,changes,sticky,off"
expect_exact "checklist menu: no task box and no mark: Mark as Checklist, running window.js checklist on" "$(checklist_menu $'# Changes\n- one') $(window_with_prefs menu changes sticky '# Changes' | json - 'd.popupmenu.menu[5].action.args.join(",")')" "${menu_around}Mark as Checklist | — | $menu_rest checklist,changes,sticky,on"
expect_exact "checklist menu: a task box in a code fence isn't one" "$(checklist_menu $'# Changes\n```\n- [ ] one\n```')" "${menu_around}Mark as Checklist | — | $menu_rest"
expect_exact "checklist menu: a blank note: greyed out" "$(checklist_menu '  ')" "${menu_around}Mark as Checklist [off] | — | Move to Trash (⌘⌫) | — | Share… [off] | Copy as Rich Text [off] | Copy as Markdown Text [off]"
print -r -- '{ "checklists": { "changes": false, "other": true } }' > $checklister_state
expect_exact "checklist menu: marked as not a checklist, with a task box: Mark as Checklist" "$(checklist_menu $v1)" "${menu_around}Mark as Checklist | — | $menu_rest"
print -r -- '{ "checklists": { "changes": true } }' > $checklister_state
expect_exact "checklist menu: marked as a checklist, with no task box: Not a Checklist" "$(checklist_menu '# Changes')" "${menu_around}Not a Checklist | — | $menu_rest"
print -r -- 'not JSON' > $checklister_state
expect_exact "checklist menu: an unreadable state.json counts as no marks" "$(checklist_menu '# Changes')" "${menu_around}Mark as Checklist | — | $menu_rest"
print -r -- '<plist><dict><key>bundleid</key><string>net.smithnz.carl.checklister</string><key>disabled</key><true/></dict></plist>' > $prefs/workflows/checklister/info.plist
expect_exact "checklist menu: Checklister disabled: no item" "$(checklist_menu $v1)" "${menu_around}$menu_rest"
print -r -- '<plist><dict><key>bundleid</key><string>com.example.caller</string><key>objects</key><array><string>net.smithnz.carl.checklister</string></array></dict></plist>' > $prefs/workflows/checklister/info.plist
expect_exact "checklist menu: only a workflow naming Checklister's bundle ID, not Checklister: no item" "$(checklist_menu $v1)" "${menu_around}$menu_rest"
expect "…and no pulse for a sticky window" "$(window_with_prefs menu changes sticky $v1 >/dev/null; env alfred_preferences=$prefs osascript -l JavaScript -e 'function run(argv) { for (const f of argv) (0, eval)($.NSString.stringWithContentsOfFileEncodingError(f, 4, null).js); return stickyWindowHasPulse(); }' $scripts/lib.js)" "false"
print -r -- $checklister_plist > $prefs/workflows/checklister/info.plist
expect_exact "checklist menu: no alfred_preferences (as in the tests above): no item" "$(window_js menu changes sticky $v1 | json - $menu_items)" "${menu_around}$menu_rest"
expect "checklist: outside Alfred, or with a bad mark: nothing" "$(window_with_prefs checklist changes sticky off 2>&1)$(window_with_prefs checklist changes sticky maybe 2>&1)" ""
rm -rf ${checklister_state:h}

# pulse.sh on its own, beside a window.js that only says it ran.
fake=$tmp/fake-scripts
mkdir -p $fake && cp $scripts/pulse.sh $fake/
print -r -- $'#!/bin/zsh -f\nprint -r -- "ran $*"' > $fake/window.js && chmod +x $fake/window.js
fake_pulse() { env alfred_workflow_cache=$cache $fake/pulse.sh changes sticky }
expect "pulse.sh, the file as recorded: doesn't run window.js" "$(fake_pulse)" ""
touch -t 202001010000 $notes/changes.md
expect "pulse.sh, the file touched but unchanged: runs it anyway, as only window.js reads the text" "$(fake_pulse)" "ran refresh changes sticky"
cp $cache/state/changes.disk $tmp/changes.disk
replace_file changes $v1
expect "pulse.sh, the file replaced with the same text: runs refresh" "$(fake_pulse)" "ran refresh changes sticky"
rm $cache/state/changes.disk
expect "pulse.sh, nothing recorded: runs refresh" "$(fake_pulse)" "ran refresh changes sticky"
print -r -- none > $cache/state/changes.disk
expect "pulse.sh, the window's note had no file: nothing to watch" "$(fake_pulse)" ""
mv $tmp/changes.disk $cache/state/changes.disk
expect "pulse.sh, a quick view's state: nothing" "$(env alfred_workflow_cache=$cache $fake/pulse.sh changes quick)" ""
expect "window.js refresh, the text unchanged: records the file, so the pulse finds nothing" "$(pulse scratchnstick_input_seconds=10) $(fake_pulse)" " "

expect "pulse, the file as recorded: nothing" "$(pulse scratchnstick_input_seconds=10)" ""
v2=$'# Changes\n- [ ] one\n- [ ] two'
expect_exact "the window's own save: saved, nothing to show" "$(window_js save changes sticky $v2) $(cat $notes/changes.md)" " $v2"
expect "…and recorded, so the pulse finds nothing" "$(pulse scratchnstick_input_seconds=10)" ""
v3=$'# Changes\n- [x] one\n- [ ] two'
replace_file changes $v3
expect "pulse after a change elsewhere, in Edit, a key pressed just now: nothing yet" "$(pulse scratchnstick_input_seconds=0.5)" ""
expect_exact "…nothing pressed for 2 s: the editor gets the file's text" "$(pulse scratchnstick_input_seconds=2 | json - 'd.update.ids.editor.text')" "$v3"
expect "…recorded, so the next pulse finds nothing" "$(pulse scratchnstick_input_seconds=10)" ""
expect_exact "…and a save from the updated editor goes ahead" "$(window_js save changes sticky "$v3!") $(cat $notes/changes.md)" " $v3!"

v4=$'# Changes\n- [x] one\n- [x] two'
replace_file changes $v4
bar=$(window_js save changes sticky $'# Changes\n- [x] one\n- [ ] two\n- [ ] three')
expect_exact "a save after a change elsewhere: a bar along the bottom asks, its line cut short in a narrow window, and the editor stops short of it" "$(print -r -- $bar | json - $bar_summary)" "false | This note changed on disk. (Replace your text with the saved copy, or keep yours?) | Replace it: $scripts/window.js resolve changes sticky replace {value:editor.text}, Keep mine: $scripts/window.js resolve changes sticky keep {value:editor.text} | 62"
expect_exact "…the file is left alone, and the state records the question" "$(cat $notes/changes.md) $(json $cache/state/changes.json d.conflict)" "$v4 changed"
expect "…while it's up, the pulse does nothing" "$(rm $cache/state/changes.disk; pulse scratchnstick_input_seconds=10)" ""
expect_exact "…until it's answered, a save, the mode switch, collapsing and the menu's Share save nothing and show nothing more, as the bar is up" "$(for c in save view collapse share; do window_js $c changes sticky mine; done)$(cat $notes/changes.md) $(json $cache/state/changes.json '[d.mode, d.collapsed].join(" ")')" "$v4 edit false"
update=$(window_js resolve changes sticky replace mine)
expect_exact "Replace it: hides the bar, gives the editor back its inset and puts the file's text in it" "$(print -r -- $update | json - '[d.update.ids.conflictbar.hidden, d.update.ids.editor.constraints.insets.bottom, d.update.ids.editor.text].join(" | ")')" "true | 10 | $v4"
expect_exact "…the question is gone from the state, and a save goes ahead" "$(json $cache/state/changes.json '"conflict" in d') $(window_js save changes sticky "$v4!") $(cat $notes/changes.md)" "false  $v4!"

replace_file changes $v1
window_js save changes sticky mine >/dev/null
update=$(window_js resolve changes sticky keep "mine {${wj}var:x}")
expect_exact "Keep mine: hides the bar and saves the editor's text over the file" "$(print -r -- $update | json - '[d.update.ids.conflictbar.hidden, "text" in d.update.ids.editor].join(" ")') $(cat $notes/changes.md)" 'true false mine {var:x}'
expect "…and a later save goes ahead" "$(window_js save changes sticky "mine too") $(cat $notes/changes.md)" " mine too"

replace_file changes $v1
window_js save changes sticky "mine, unanswered" >/dev/null
before=$(ls $notes | wc -l)
window_js quit changes sticky "mine, unanswered"
expect_exact "quit with the bar unanswered: the change elsewhere stays" "$(cat $notes/changes.md)" "$v1"
expect "…and the editor's text is saved as a new note" "$(( $(ls $notes | wc -l) - before )) $(grep -l -x 'mine, unanswered' $notes/*.md | wc -l | tr -d ' ')" "1 1"
rm -f -- $(grep -l -x 'mine, unanswered' $notes/*.md)

window_js launched changes sticky edit >/dev/null
rm $notes/changes.md
bar=$(window_js save changes sticky "typed after it went")
expect_exact "a save after the note was deleted elsewhere: the other question, and the note isn't written" "$(print -r -- $bar | json - $bar_summary) $([[ -e $notes/changes.md ]] && print written || print absent)" "false | This note was deleted elsewhere. (Keep your text as a note, or close it?) | Keep it: $scripts/window.js resolve changes sticky keep {value:editor.text}, Close: $scripts/window.js resolve changes sticky discard {value:editor.text} | 62 absent"
expect "…the state records it" "$(json $cache/state/changes.json d.conflict)" "gone"
window_js resolve changes sticky keep "typed after it went" >/dev/null
expect "Keep it: the note is written again" "$(cat $notes/changes.md)" "typed after it went"
rm $notes/changes.md
window_js save changes sticky "again" >/dev/null
update=$(window_js resolve changes sticky discard "again")
expect "Close: closes the window, and marks the state gone" "$(print -r -- $update | json - 'JSON.stringify(d.finish)') $(json $cache/state/changes.json d.gone)" "{} true"
window_js quit changes sticky "again"
expect "…so quit writes nothing, and removes the state" "$([[ -e $notes/changes.md ]] && print written || print absent) $([[ -e $cache/state/changes.json ]] && print state || print no-state)" "absent no-state"

replace_file changes $v1
bundle=$(open_note alfred_preferences=$prefs stick changes)
window_js launched changes sticky edit >/dev/null
rm $notes/changes.md
window_js save changes sticky "typed, then closed" >/dev/null
window_js quit changes sticky "typed, then closed"
expect "quit with the deleted question unanswered: the note is kept" "$(cat $notes/changes.md)" "typed, then closed"

bundle=$(open_note alfred_preferences=$prefs stick changes)
window_js launched changes sticky edit >/dev/null
rm $notes/changes.md
expect "pulse after the note was deleted elsewhere, in Edit, nothing pressed for 2 s: the window closes" "$(pulse scratchnstick_input_seconds=10 | json - 'JSON.stringify(d.finish)') $(json $cache/state/changes.json d.gone)" "{} true"
window_js quit changes sticky ""
expect "…and quit doesn't write it again" "$([[ -e $notes/changes.md ]] && print written || print absent)" "absent"

replace_file changes $v1
note_mode changes view
bundle=$(open_note alfred_preferences=$prefs stick changes)
window_js launched changes sticky view >/dev/null
replace_file changes $v3
update=$(pulse scratchnstick_input_seconds=0)
expect_exact "pulse after a change elsewhere, in Preview, even while typing elsewhere: the page reloads with the file" "$(print -r -- $update | json - 'Object.keys(d.update.ids).join(" ")') $(page_text $bundle)" "web $v3"
expect_exact "…and a tick on the reloaded page goes ahead" "$(window_js tick changes sticky 2 x) $(cat $notes/changes.md)" " $v4"
expect "…and is recorded, so the pulse finds nothing" "$(pulse scratchnstick_input_seconds=10)" ""
window_js collapse changes sticky "" >/dev/null
replace_file changes $'# Changed while collapsed\n'
update=$(pulse scratchnstick_input_seconds=10)
expect "collapsed: the collapsed title is replaced with the new title" "$(print -r -- $update | json - 'd.replace.ids.collapsedtitle.text + " " + d.replace.ids.collapsedtitle.hidden')" "Changed while collapsed false"
window_js quit changes sticky ""

open_note quick changes >/dev/null
window_js launched changes quick edit >/dev/null
replace_file changes $v3
bar_summary='[d.replace.ids.conflictbar.hidden, d.replace.ids.conflictbar.components[1].components.map(l => l.text).join(" "), d.replace.ids.conflictbar.components[2].components.map(b => b.text + ": " + b.events[0].action.args.join(" ")).join(", "), d.update.ids.keyhints.hidden, d.update.ids.editor.constraints.insets.bottom].join(" | ")'
expect_exact "a quick view: a save after a change elsewhere shows the bar too, two lines in place of the key hints" "$(window_js save changes quick mine | json - $bar_summary)" "false | This note changed on disk. Replace your text with the saved copy, or keep yours? | Replace it: resolve changes quick replace {value:editor.text}, Keep mine: resolve changes quick keep {value:editor.text} | true | 52"
expect_exact "…a save while it's up: nothing more to show, nothing saved" "$(window_js save changes quick "mine!") $(cat $notes/changes.md)" " $v3"
expect "…the mode switch: stays in Edit" "$(window_js view changes quick "mine!") $(json $cache/state/changes.json d.mode)" " edit"
update=$(window_js resolve changes quick replace "mine!")
expect_exact "…Replace it: the bar goes, the key hints and the editor's inset come back, and the editor gets the file's text" "$(print -r -- $update | json - '[d.update.ids.conflictbar.hidden, d.update.ids.keyhints.hidden, d.update.ids.editor.constraints.insets.bottom, d.update.ids.editor.text].join(" | ")')" "true | false | 28 | $v3"
replace_file changes $v1
window_js save changes quick mine >/dev/null
window_js quit changes quick mine
expect_exact "…and quit with it unanswered keeps the change and saves the text as a new note" "$(cat $notes/changes.md) $(grep -l -x mine $notes/*.md | wc -l | tr -d ' ')" "$v1 1"
rm -f -- $(grep -l -x mine $notes/*.md)

open_note quick changes >/dev/null
window_js launched changes quick edit >/dev/null
rm $notes/changes.md
expect "Move to Trash on a note deleted elsewhere: closes the window" "$(window_js trash changes quick mine)" '{"finish":{"variables":{"close_view":"1"}}}'
window_js quit changes quick mine
expect "…and quit doesn't write it again" "$([[ -e $notes/changes.md ]] && print written || print absent)" "absent"

replace_file changes $v1
open_note quick changes >/dev/null
window_js launched changes quick edit >/dev/null
replace_file changes $v3
expect_exact "Move to Trash on a note changed elsewhere: the bar, and nothing trashed" "$(window_js trash changes quick mine | json - 'd.replace.ids.conflictbar.hidden') $(cat $notes/changes.md)" "false $v3"
window_js quit changes quick mine
rm -f -- $notes/changes.md $(grep -l -x mine $notes/*.md) $notes/.scratchnstick/changes.json

# Sticky windows.
mkdir -p $cache/state && print -r -- '{"form":"sticky","pid":'$$',"mode":"edit"}' > $cache/state/vars.json
expect "a sticky state whose process isn't Alfred UI doesn't count" "$(open_note quick vars)" "$cache/quick/vars.alfredui"
expect "stick_note: sticks the note it names, ignoring new" "$(open_note new=1 stick_note="v{${wj}var:x}" stick 'ignored' 2>&1 | tail -1)" "$cache/windows/v{var:x}.alfredui"

print
if (( failures )); then print "FAILED: $failures"; exit 1; else print "All passed"; fi
