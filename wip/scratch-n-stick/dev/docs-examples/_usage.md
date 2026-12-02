# Screenshot notes: intended usage

Notes for the user guide's screenshots, installed by `dev/docs-examples.js install` (see its comment). Only `docs-<n>-<name>.md` files are installed as notes, so this file isn't; the files in `files/` (02's image) are copied beside them. The number is each note's place in the results list, newest first.

## The notes

| #   | Title                             | Look                      | Starts as  | For                                                                       |
| --- | --------------------------------- | ------------------------- | ---------- | ------------------------------------------------------------------------- |
| 01  | Hi Jo,                            | default colour, mail      | Edit       | List only: a reply being drafted                                          |
| 02  | Planning call — Thu 2pm           | Purple, user-group        | Preview    | Quick view in Edit and Preview: headings, a list, an image, a link, tasks |
| 03  | Lisbon trip 🧳                     | Blue, plane               | 📌💤 Preview | Sticky note: a checklist kept on the desktop                              |
| 04  | Parcel from the camera shop…      | Grey                      |            | List only: a one-line note split into title and preview                   |
| 05  | Shrink screenshots for the web    | Grey, laptop              | Preview    | List only (or Preview, for a code block)                                  |
| 06  | Lemon and herb roast chicken      | Yellow, utensils          | 📌💤 Preview | Sticky note: a recipe on screen while cooking                             |
| 07  | Gift ideas for Mum's 70th         | Pink, gift                |            | List only                                                                 |
| 08  | Bins out tonight 🗑️                | Green, 64 pt              | 📌💤 Preview | Sticky note: a one-line banner; no preview in the list                    |
| 09  | Wi-Fi for guests                  | default colour, house     | Preview    | List only                                                                 |
| 10  | Books people have recommended     | Purple, book-open         |            | List only                                                                 |
| 11  | Ideas for the December newsletter | default colour, lightbulb |            | List only                                                                 |

## Shots

- **The results list** (`scratch`, no query): all eleven, with "just now" down to a date, and 📌💤 on 03, 06 and 08. For a 📌 as well, stick 03 first and leave it open.
- **Searching** the whole text: `aisha` finds 02 and 10, where the name is only in the body.
- **Quick view, Preview**: ↩ on 02, showing the timeline image, the link and the tasks.
- **Quick view, Edit**: ↩ on 02, then ↩ again to switch to Edit, showing the image's and the link's Markdown.
- **Sticky notes on the desktop**: ↩ on 03, 06 and 08 to stick them, arranged together (blue, yellow and green). 08 opens 420 pt wide, with its text on two lines: drag it to about 650 pt wide for a one-line banner. Collapse 06 or 03 to show a collapsed strip.
- **The sticky notes list** (`sticky`): with 03 and 08 open and 06 closed, so it shows open notes, then a closed one with 💤.
- **The colour and icon pickers**: on 07 or 10, which aren't used elsewhere.

Run `dev/docs-examples.js install` again between shots to reset the text (ticked boxes, say), looks and dates. It needs the sticky notes closed, and forgets where they were on the desktop, so arrange the sticky notes shot last.

### Remember
- Screenshot on Retina display for best quality images
- Use macOS Dark theme
- Generic gradient blue background for the sticky note layout
