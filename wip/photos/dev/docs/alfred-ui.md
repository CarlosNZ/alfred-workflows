# Alfred behaviour

What Alfred does that the workflow depends on, found by testing (macOS 27.2, Alfred 6.0.3) and mostly not in Alfred's docs. Check these after Alfred updates. Part of Photos' [developer notes](../../DEVELOPMENT.md).

## Grid View

- **An input script gets the connected object's argument as argv** (`inputtype` 1, `inputfile` the script), and prints Script Filter JSON. Items' `icon.path`, `quicklookurl` and `variables` work as in a Script Filter, and the variables reach the objects after it.
- **Images load as their cells scroll into view**, and an image file written after the grid opened still appears when its cell is shown. So the grid can open with only its first screenfuls' thumbnails written.
- A 1,324-item grid scrolls smoothly.
- Config keys used: `columncount`, `imageaspect` (2), `filterable`, `fixedorder`, `showtitles`, `titlesinfooter`, `showsubtitles`, `subtitlesinfooter`, `loadingtext`.

## Alfred and the Photos permission

- Alfred 6's `Info.plist` has usage strings for Apple Events, Music, Calendars, Contacts and Reminders, but not Photos, so no process Alfred is responsible for can be granted Photos access. See [the helper app](helper.md#why-an-app).

## Loading a newly linked workflow

- After `wf link`, Alfred may not have loaded the workflow yet: AppleScript `search` with its keyword does nothing until `reload workflow "<bundle id>"`.
