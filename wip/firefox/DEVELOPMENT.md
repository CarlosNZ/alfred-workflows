# Firefox

Developer notes for a workflow that searches Firefox's open tabs and bookmarks, with each site's favicon as the result icon. Enter switches to the tab or opens the bookmark. Nothing is built yet: these notes hold what's known about reading Firefox's data and switching to a tab from outside it.

There are many tab and bookmark workflows for Chrome, which has an AppleScript dictionary for its tabs, but few for Firefox, whose dictionary has nothing for tabs. [alfred-firefox](https://github.com/deanishe/alfred-firefox) gets around that with a companion browser extension (see [Not used](#not-used)).

Everything here works with what ships with macOS: `sqlite3`, JXA and System Events.

## The profile

Firefox keeps each profile in `~/Library/Application Support/Firefox/Profiles/<profile>/`, and `profiles.ini` next to `Profiles/` names them and marks the default. Firefox Developer Edition uses a profile of its own, so the profile needs to be a User Configuration setting, defaulting to the one `profiles.ini` marks.

macOS refuses reads of `~/Library/Application Support/Firefox` from an ordinary process ("Operation not permitted", even outside Claude Code's sandbox), so this is TCC privacy protection, not file permissions. Alfred will most likely need Full Disk Access to read it.

## Open tabs

While Firefox runs, it saves its windows and tabs to `sessionstore-backups/recovery.jsonlz4` about every 15 seconds (`browser.sessionstore.interval`), so the list can be that far behind. `sessionstore.jsonlz4` in the profile folder is written only at quit.

The JSON has `windows[].tabs[]`. A tab's `entries` is its back/forward history and `index` is 1-based, so the current page (`url`, `title`) is `entries[index - 1]`. A tab also has `pinned`, `hidden` and `image` (its favicon's URL, sometimes a `data:` URI). Tab groups and which of them are collapsed should be in the window's data too; the field names still need checking against a real file.

### Decompressing it

A `.jsonlz4` file is Mozilla's own format: the 8 bytes `mozLz40\0`, the decompressed size as a little-endian uint32, then a single raw LZ4 block. No macOS command reads it, but Foundation's `-[NSData decompressedDataUsingAlgorithm:error:]` with `NSDataCompressionAlgorithmLZ4` reads Apple's LZ4 framing, so the raw block can be wrapped in that framing and decoded from JXA. The framing is `bv41`, the decoded size (uint32 LE), the block size (uint32 LE), the block, then `bv4$` to end the stream. This works on a small hand-made block. It hasn't been tried on a real session file, which can be several MB.

## Bookmarks

Bookmarks are in `places.sqlite`: `moz_bookmarks` rows with `type` 1 are bookmarks, `fk` points to `moz_places.id` (which has the `url`), and `parent` gives the folder, for showing the folder path. Folders are `type` 2.

Firefox holds the database open in WAL mode. Opening it as `file:<path>?immutable=1` with `sqlite3 -readonly` works while Firefox runs, but `immutable` ignores `places.sqlite-wal`, so changes not yet checkpointed into the main file would be missing. Copying `places.sqlite` and `places.sqlite-wal` to the workflow cache and opening the copy avoids that.

## Favicons

Icons are in `favicons.sqlite`, which is locked the same way. `moz_pages_w_icons` has the page URLs (`page_url`), `moz_icons` the images (`icon_url`, `width`, the image in `data`), and `moz_icons_to_pages` links them (`page_id`, `icon_id`). A page can have several sizes; pick the one closest to Alfred's icon size.

Each icon is written once to a file in `$alfred_workflow_cache` and used as the result's icon path, for tabs and bookmarks alike. The data can be PNG, ICO or SVG. Alfred probably can't show SVG, so those need converting or fall back to a generic icon.

## Switching to a tab

Two ways, used together: click the tab through accessibility when it's in the tab strip, and otherwise use Firefox's own tab search in the address bar. Both need Alfred to have Accessibility permission. Normal tabs, pinned tabs and tabs in collapsed groups have all been switched to this way.

### Accessibility

Path from the window to the tab strip: the window's first `AXGroup`, then the `AXToolbar` whose description is "Browser tabs", then its `AXTabGroup`. Going straight there takes about 140 ms from JXA, but walking the window's whole tree takes several seconds.

- Each tab is an `AXRadioButton` (subrole `AXTabButton`) whose title is the tab's title. `AXSelected` marks the active tab, and `AXPress` switches to it, even with Firefox in the background.
- Pinned tabs are in the strip like any other. Nothing marks them as pinned (they're just icon-width), but the session data says which they are.
- A tab group is an `AXButton` whose description is the group's name, with `AXExpanded`, and its tabs follow it in the strip. `AXPress` on it doesn't expand or collapse the group.
- Tabs in a collapsed group aren't in the tree at all, except the group's active tab, which Firefox keeps showing in the strip.
- `AXARIAPosInSet` and `AXARIASetSize` count only the tabs in the strip, so a tab's position in the session data doesn't match its position here once a group is collapsed.
- The strip gives titles, not URLs, so a tab is found by title, which is ambiguous when two tabs share one.

### Address bar tab search

For a tab the strip doesn't show: activate Firefox, press ⌘L, type `% ` and the tab's title, press ↓, then Enter. Typing `% ` puts the address bar into its Tabs search mode, which searches every open tab, including those in collapsed groups. In that mode no result is selected until ↓, and Enter on its own does nothing. Delays of 0.2 s after activating, 0.1 s after ⌘L and 0.5 s after typing were enough.

Switching to a tab in a collapsed group leaves the group collapsed, with that one tab showing in the strip while it's active.

This brings Firefox to the front and depends on keystroke timing, so it's the fallback, not the main way.

## Possible features

Beyond tabs and bookmarks, roughly in order of usefulness. All of it comes from the same profile folder, and none of these files has been read yet, so the names here are unconfirmed.

### More to search

- **History**: `moz_places` and `moz_historyvisits` in `places.sqlite`. Each place has a `frecency`, Firefox's own score mixing how often and how recently it was visited, which would also rank tab and bookmark results.
- **Recently closed tabs and windows**: the session data keeps each window's closed tabs and a list of closed windows, so a closed tab can be found by its title. Reopening one opens its URL in a new tab, without its back/forward history.
- **Tabs on other devices**: with Firefox Sync, the profile keeps a copy of the tabs open on the user's other devices (in `synced-tabs.db`). Selecting one opens its URL here.
- **Bookmark tags and keywords**: tags are bookmark folders under the tags root in `moz_bookmarks`, so they can be matched alongside titles. Keywords are in `moz_keywords`.

### Actions on results

- **Copy a link**: the URL, or a Markdown link with the title, on a modifier key.
- **Close a tab**: switch to it, then ⌘W.
- **Containers**: container names and colours are in `containers.json`, and the session data gives each tab's container, so a result can show which container a tab is in. That matters when the same site is open in more than one. Opening a bookmark in a chosen container needs the Multi-Account Containers extension's support for a special container URL, so leave it out to begin with.

### Less valuable

- **The current page**: copy its URL or title with nothing to search. The address bar's accessibility value gives the URL without delay, but may be shortened (no `https://`). The session data has the full URL, up to 15 seconds behind.
- **Saved tab groups**: closed groups Firefox keeps can be listed, but reopening a whole group from outside Firefox would be awkward.
- **Downloads**: their history is in `places.sqlite`, and a result could reveal the file in Finder. Alfred's file search mostly covers it.
- **Launching a profile**: open Firefox or Developer Edition with a chosen profile. It fits with the profile setting the workflow needs anyway.

Saved passwords, form history and cookies stay out: they're sensitive, mostly encrypted, and don't belong in a search tool.

## Not used

- **A companion extension** with a native messaging host is the most robust way (the extension API can focus any tab directly and gives a live tab list with favicon URLs), and it's what alfred-firefox does. But the extension has to be signed by Mozilla, the host has to be registered in `~/Library/Application Support/Mozilla/NativeMessagingHosts/`, and since Firefox starts the host, Alfred needs another channel to reach it. Worth it only if accessibility and the address bar both turn out unreliable.
- **Remote debugging (WebDriver BiDi or Marionette)** needs Firefox started with a flag, so it doesn't suit everyday use.

## Still to do

- Check that Alfred, run as itself, can read the profile folder, and what to tell users who haven't given it Full Disk Access.
- Decode a real `recovery.jsonlz4` with the Foundation workaround, and confirm the field names for pinned tabs, favicons, tab groups and collapsed groups.
- Switching across windows: raise the right window (`AXRaise`) before pressing the tab, including minimised windows and windows on other Spaces.
- Tabs that share a title: find out whether the `% ` search also matches URLs, which would tell them apart.
- Profile setting, including Developer Edition.
- SVG favicons.
