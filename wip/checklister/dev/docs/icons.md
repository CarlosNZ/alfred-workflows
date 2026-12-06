# Icons

The result icons, the lists' badges from Scratch'n'Stick, and the workflow's own icon. Part of Checklister's [developer notes](../../DEVELOPMENT.md).

## The result icons

From Lucide, drawn by `dev/make-icons.sh` into `icons/` at 256 px from `dev/lucide/` (lucide-static 1.80.0, as SnS's), each in the colour it lists, with Lucide's licence in `icons/`:

| Row | Lucide icon | Colour |
|---|---|---|
| An open item | `square` | grey |
| A done item | `square-check` | sage |
| Untick all | `list-restart` | the workflow icon's apricot |
| Clear completed tasks | `list-x` | muted red, as it deletes |
| Add, and a list with no tasks | `circle-plus` | blue |
| A list without a badge | `list-checks` | grey |
| No checklists yet | `list` | grey |
| Errors | `triangle-alert` | red |

- A coloured icon is one PNG for light and dark themes, in a mid-tone that reads on both.
- A grey one has a version for each, `<name>-light.png` and `<name>-dark.png`, picked by whether Alfred's theme is dark (`alfredThemeIsDark`, as SnS decides it for its quick views), as one opaque grey vanishes where a translucent theme shows something of the same brightness behind it. The greys are macOS's secondary label colour, black at 50% opacity in light and white at 55% in dark: being see-through, they keep their contrast with whatever is behind.
- A done item is told apart by colour rather than drawn lighter: a pale icon that recedes on a light theme is the brightest thing in its row on a dark one.

## Badges from Scratch'n'Stick

A list in `checklists` has its note's badge from SnS's results (its icon on its colour), so it looks the same in both. A note with no icon has a dot in SnS; here it has the list icon drawn in its colour instead, so every row still reads as a checklist: in the tint on a dark Alfred theme, and in the control colour on a light one, where the tint is too pale to see. The theme is read rather than left to the SVG, as an SVG's `prefers-color-scheme` is ignored in a result icon.

- Badges aren't drawn here: Checklister uses the files SnS has drawn into `icons/` in its cache folder (see SnS's [What ships and what's made on demand](../../../../release/scratch-n-stick/dev/docs/colours-and-icons.md#what-ships-and-whats-made-on-demand)), found by name: the first file named `badge-<icon>-<tint>-….svg`. The rest of the name (the control colour, the Lucide version, a hash of SnS's drawing code) is left as a wildcard.
- A note's sidecar (`.scratchnstick/<id>.json`, read only) gives its `colour` slot and `icon`. A slot that isn't one, or none, is SnS's `default_colour`, or slot 1.
- The slot's colours are the hex colours in SnS's `colour_<slot>` setting, the tint and then the control colour: from SnS's `prefs.plist`, else the default in SnS's `info.plist`, so a customised palette is read as SnS reads it, with no copy of the default colours here. A setting with only a tint has its control colour worked out by SnS, which Checklister reads from the name of any badge or dot SnS has drawn in that tint.
- The coloured list icon is `list-checks`, as the grey list icons draw it, in an SVG in Checklister's cache, `icons/list-<colour>.svg`, written whenever it isn't what the code draws, so a change to the drawing needs no new name. A few hundred bytes each, they aren't swept.
- SnS draws a badge when a result needs it, not when an icon is chosen in a window, so an icon that hasn't been in SnS's results yet in that colour shows as the coloured list icon until it has.
- The grey list icon is for macOS 12, which can't show SVG icons (and where SnS draws no badges), a palette slot SnS can't read, a tint-only colour SnS hasn't drawn anything in on a light theme, and notes folders that aren't SnS's.
- The sidecars' folder and SnS's `icons/` folder are among the paths the rerun cache stamps (see [The rerun cache](rerun.md#the-rerun-cache)), so a new colour or icon, or a badge SnS has just drawn, shows the next time `checklists` opens.
- Reading the settings and one sidecar per list takes about 3 ms for a handful of lists.

## The workflow's icon

`dev/icon.svg`, edited by hand: a checklist on SnS's slate tile, two items ticked and one open, the boxes in apricot (`#E59A5C`, shading to `#DA8C4E`) and the writing in the slate's grey ink. The tile and its gradient are copied from SnS's `dev/slate.svg`, so a change to one is made in the other by hand. `icon.png`, 512 px, is rendered from it with `rsvg-convert -w 512 -h 512 dev/icon.svg -o icon.png`, as SnS's icons are (see SnS's [The workflow's own images](../../../../release/scratch-n-stick/dev/docs/colours-and-icons.md#the-workflows-own-images)).
