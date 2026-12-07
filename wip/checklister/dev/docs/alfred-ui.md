# Alfred behaviour

What Alfred does that the workflow depends on, found by testing (Alfred 6) and mostly not in Alfred's docs. Check these after Alfred updates. Part of Checklister's [developer notes](../../DEVELOPMENT.md).

## What Alfred does on a rerun

- **The selection follows the selected result's `uid`** to wherever it is in the new results, except when the first result is selected, where the selection stays on the first result.
- **When the selected `uid` is gone** from the new results, the selection goes to the first result.
- **↑ on the first result** wraps to the last when the cursor is at the end of the query, as it is after typing the keyword or choosing a list in `checklists`. When Alfred opens with its last query shown and selected, ↑ goes back through the query history instead.

## Variables and chaining

- **A Script Filter's own top-level `variables`** come back to it on every rerun, after an action on a `vitoclose` connection, when the query is edited, and when its own action connects back to it. They're cleared when Alfred is opened again.
- **A result's `variables`** reach a Script Filter chained after it, and stay through its reruns, but are gone after an action from it on a `vitoclose` connection.
- **A result's `arg`** becomes the query of a Script Filter chained after it, shown in Alfred's query field.
- **A Conditional between two chained Script Filters** changes neither: the result's `variables` and empty `arg` reach the second as they would directly.
- **An Arg and Vars after a trigger** (a Universal Action or External Trigger) that sets a variable to `{query}` and passes on an empty argument opens the Script Filter after it with an empty query, the query field showing only what's typed. The variable keeps line breaks and quotes, and reaches the Script Filter and the action after it.
- **A Script Filter with no keyword** opens from a trigger connected to it, and can't be opened by typing.
- **A Script Filter that its own action connects back to** (through a Run Script on a `vitoclose` connection) runs again at once, with the Run Script's `arg` as its query. The query field shows only that, without the keyword, with the workflow's icon at the right, and the selection goes to the first result.

## Staying open

- **"Don't close the Alfred Window on actioning result"**, in a connection's Connection Configuration sheet, is saved as `vitoclose: true` on the connection. Alfred's help says it's meant for chaining input objects, and for a following input object that displays instantly; it works for a Run Script too, with keys still working after ↩ (↩ ↓ ↩ ticks two items).
- Alfred doesn't run a Script Filter again after an action on such a connection; it shows the change at its next `rerun` (0.1 to 5 s).

## Filtering results

With "Alfred filters results" on, the script runs with an empty query, once when it opens and on any `rerun` (see below), and Alfred keeps its order.

- **Mode 2**, "word matching, any order": every word of the query, in any order, each from the start of a word in the title, ignoring case and accents. `cafe` and `shopping café` both find "Café Shopping", but `opping` doesn't.
- Mode 0 needs the words in order (`store hard` doesn't find "Hardware store"), and mode 1 matches the query from the start of the title only.
- A query that matches no result shows Alfred's fallback searches, and ↩ there runs the first fallback.
- **`rerun` stops once a query is typed**: the Script Filter reruns while the query is empty, and not again after the first keystroke, so a change made with a query never shows.

## Result rows

- **A title is cut at its first line break**: the rest of the title isn't shown.

## Keys

A posted ⌥↩ reaches Alfred as a plain ↩, whether the Option flag is set on posted key events (with Option key down and up around them) or sent by System Events' `key code 36 using option down`, so ⌥↩ has to be pressed by hand. SnS found the same for ⌘↩ (see SnS's [Alfred UI](../../../../release/scratch-n-stick/dev/docs/alfred-ui.md#shortcuts-and-keys)).
