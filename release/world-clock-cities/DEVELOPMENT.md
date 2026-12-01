# World Clock

Developer notes for a workflow that shows the current time in each city from the macOS Clock app's World Clock list. So far it shows clock mode and meeting mode as designed in [Results layout](#results-layout). This file also records how the data can be read, and ideas for what comes next. The user guide is in [README.md](README.md).

## Terminology

These are the terms used throughout this file and the code:

- **Clock mode:** the results answer "what's it like there?": each city's time, its offset from you, and its sunrise and sunset, with the phase of the day as the icon. `wcc` alone, and a search for a city, show it. See [Clock mode](#clock-mode).
- **Meeting mode:** the results answer "does this time suit them?": each city's time with its weekday and working status, with the working status as the icon. A typed time shows it. See [Meeting mode](#meeting-mode). In code, the `meeting` flag.
- **Now** and **a typed time:** the moment either mode shows. A typed time is a **clock time**, a time of day (`3pm`, `9am mon London`), or a **relative time** (`+5`, `-90m`), which moves with the clock. Meeting mode now is the relative time `+0` (`wcc +`). In code, `typed`, null for now.
- **Mode switch:** a `-` at the end of the query, after a space, which shows the other mode for the same moment (`wcc 3pm London -`). See [Switching modes](#switching-modes).
- The **detail view** follows the results, so it shows their moment in their mode.

"Clock" also names the Clock app, where the cities come from, and a **clock change**, a daylight saving transition; neither has anything to do with clock mode.

## To-do

- [ ] **Short country names:** fill in the name-to-show column of `resources/clock-countries.csv` and use it in `lib/format.js` (see [City properties](#city-properties)).

## Design

- **One keyword**, `wcc` by default (User Configuration variable `keyword`; `wc` is taken by Word Count). `wcc` alone lists every city. What's typed after it decides the mode: text starting with a digit, `+` or `-` is a time to convert (`wcc 3pm`, `wcc 9am London`, `wcc +5` for five hours from now; see [Time input](#time-input)); anything else narrows the list (`wcc new` matches New York and New Zealand). A time shows meeting mode, and anything else clock mode, now: meeting planning is a mode of the one keyword rather than a separate keyword. A `-` at the end switches to the other mode for the same moment (see [Switching modes](#switching-modes)).
- **A hotkey for clock mode** only, for glancing at the times. A hotkey for meeting mode would save nothing, since a time has to be typed anyway. Ship it unassigned so each user picks their own.
- **JXA**, in external script files run as Script Filters (type 8, input as argv). JXA reads the plist and does all time zone maths through Foundation (`NSTimeZone`), so nothing needs installing. One Script Filter handles every mode, with its logic split across files in `lib/` (see [Code layout](#code-layout)).
- **The local city** (the home city, 🏠) is the Mac's own city in Clock's list. It's the reference for relative values ("+11 hrs", and the weekday shown when a city's date differs), so it follows the Mac's current time zone (`NSTimeZone.localTimeZone`) when travelling. The zone is all macOS gives: the locale (e.g. `en_NZ`) doesn't change with location, and the city chosen in Date & Time is stored only as an opaque `AppleMapID`. `findLocalCity` takes, in order: the city named in the "Home city" text field (`home_city`, see [Configuration](#configuration)) while it keeps the same time as the Mac (the same UTC offset now and the same next clock change, `clockKey`), so a home city set before travelling is ignored; the first city, in Clock's order, whose zone name is the Mac's; and the first whose zone is an alias of the Mac's. Aliases keep their own names in Foundation (`Australia/Canberra` is never reported as `Australia/Sydney`), so they're found by their zone data (`NSTimeZone.data`), which is the same. A city in another zone that only keeps the same time today isn't matched unless it's named: matched by time, Singapore would be the local city of a Mac in Hong Kong whenever it came first in Clock. With no match there's no local city, and a city with the Mac's time shows "±0 hrs". When several cities share the Mac's zone (Auckland and Wellington), the first in Clock's order wins unless one is named.

### City properties

What the workflow knows about each city, and where each value comes from. How they're shown is in [Results layout](#results-layout).

Values marked ⏱ depend on a moment in time: now, or a typed time. The functions computing them take that moment as input, so both modes share them, at either moment.

A typed time always means its next occurrence (now or later), since typed times are for planning ahead: at 3:30pm, `wcc 3pm` is 3pm tomorrow in the Mac's zone, while at exactly 3:00pm it's now. `wcc 9am London` is the next 9am in London's zone. Every result at a typed time shows its city's weekday, so each row says which day the time falls on there.

| Property                      | Source                   | Derivation                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| ----------------------------- | ------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| City name                     | `name`                   | As stored; already localized for the entry's `languageCode`.                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| Country                       | `countryName`            | As stored. For a city-state (Singapore), the subtitle leaves the country out, since the title already names it: a city counts as one when `displayNameIncludingCountryUsesOnlyCountry` is true, or when its country has the same name, since Clock doesn't set that flag on every city-state. Shown shortened where `lib/format.js` has a short name (Great Britain → UK, U.S.A. → USA).                                                                                                                  |
| Flag                          | `localeCode`             | Kept as the country code; shown by mapping each letter to a regional indicator symbol (A–Z → U+1F1E6–U+1F1FF), so `NZ` → 🇳🇿. No flag if the code is missing or isn't two letters.                                                                                                                                                                                                                                                                                                                          |
| Local city                    | `timeZone`               | See [Design](#design).                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
| ⏱ Local time                  | `timeZone`               | The moment, shown with `NSDateFormatter`, the city's `timeZone` and the time format setting: by default a short time style, which follows the Mac's date and time settings, including 24-hour time (see [Configuration](#configuration)).                                                                                                                                                                                                                                                                 |
| ⏱ Day label                   | `timeZone`               | After the time. In clock mode now, "Yesterday" or "Tomorrow" when the city's calendar date differs from the Mac's ("11:33 PM Yesterday"), or its weekday when it's two days away (UTC−11 and UTC+14, for an hour a day): it's about now, relative to you. In meeting mode, and at a typed time, the full weekday, always ("1:33 AM Thursday"), since "Tomorrow" would be ambiguous when the reference is a typed day, and weekends matter for meetings.                                                   |
| ⏱ UTC offset                  | `timeZone`               | In minutes, from `NSTimeZone.secondsFromGMTForDate`. Shown as e.g. "UTC+13", "UTC+5:45", after the offset from local in clock mode's subtitle.                                                                                                                                                                                                                                                                                                                                                            |
| ⏱ Offset from local           | `timeZone`               | The city's UTC offset minus the Mac's, e.g. "+11 hrs", "−2 hrs", "−7h 15m", "±0 hrs".                                                                                                                                                                                                                                                                                                                                                                                                                     |
| ⏱ Upcoming clock change       | `timeZone`               | `NSTimeZone.nextDaylightSavingTimeTransitionAfterDate` for the date, and `secondsFromGMTForDate` on either side of it for the shift (e.g. London 28 Mar 2027, +1h; Tokyo none). Shown in clock mode now only when it's within 7 days. At a typed time, the change that matters is the one between now and then (`clockChangeFromNow`, below).                                                                                                                                                             |
| ⏱ Working status              | `timeZone`, `localeCode` | The city's local hour against a working day from User Configuration, and its weekday against its country's weekend: e.g. working, evening, asleep, weekend. The main value in meeting mode.                                                                                                                                                                                                                                                                                                               |
| ⏱ Daylight state              | `latitude`, `longitude`  | The sun's elevation, from the solar position calculation below, in bands that don't overlap, so each city has one state: day (above 6°), golden hour (6° down to sunrise/sunset at −0.833°), civil twilight (to −6°), nautical twilight (to −12°), astronomical twilight (to −18°), night (below −18°). Photographers' golden hour usually runs to −4°, overlapping civil twilight; here the horizon splits them. Golden hour and the twilights are named in the detail view, beside the sun's elevation. |
| ⏱ Phase of the day            | `latitude`, `longitude`  | The sun's elevation and whether it's rising or setting (before or after solar noon), as one of the [phases of the day](#phases-of-the-day): night, dawn, sunrise, morning, afternoon, sunset, dusk. Shown as an icon.                                                                                                                                                                                                                                                                                     |
| ⏱ Previous and next sun event | `latitude`, `longitude`  | The previous sunrise or sunset and the next. The nearer is shown with the time since or until it, e.g. "Sunset in 2h" or "Sunset 41m ago", in the detail view.                                                                                                                                                                                                                                                                                                                                            |
| ⏱ Sunrise and sunset          | `latitude`, `longitude`  | When the sun's elevation crosses −0.833° (horizon, allowing for refraction and the sun's disc). The day's are shown in clock mode's subtitle.                                                                                                                                                                                                                                                                                                                                                             |
| ⏱ Day length and change       | `latitude`, `longitude`  | Sunset minus sunrise; the change is today's length minus yesterday's, e.g. "10h 12m, +2m/day".                                                                                                                                                                                                                                                                                                                                                                                                            |

Country names come from `Localizable_Countries.loctable` in `/System/Library/PrivateFrameworks/AppSupport.framework/Versions/A/Resources/`: a name for each of 242 country codes, plus 15 per-city overrides keyed by city identifier (London → England, Hong Kong → Hong Kong SAR, China), in each language Clock supports. English has four versions (`en`, `en_GB`, `en_AU`, `en_CA`), which differ only for US (U.S.A./USA), AE (U.A.E./UAE), VI and MO. `resources/clock-countries.csv` lists them all, with a column for the name to show. TO-DO: fill in that column and use it as the short-name map in `lib/format.js`, applied only to entries whose `languageCode` is English (`en` or `en_…`); other languages show the stored name.

`describeCity` (in `lib/cities.js`) computes them all for a city at a moment, as one object of raw values: times are `Date`s, including the moment itself, and are shown in the city's time zone; offsets, durations and day lengths are in minutes; states are codes (`goldenHour`, `polarNight`); the day label is a `dayOffset` of whole days, −2 to 2; the clock change between now and a typed time is a `clockChangeFromNow` of `{ date, shiftMinutes, daysFromNow, isPast }`, or null (always null now); the working day detail is a `workingDayTiming` of `{ untilStart }`, `{ untilEnd }` or `{ sinceEnd }`, in minutes, or `{ nextWorkday }`, a weekday; the country is as stored, with its code. All text, including times, offsets, flags and short country names, comes from `lib/format.js`, so display options (such as a time format) only touch that layer. The local city is an `isLocal` flag, decided once over the whole list (`findLocalCity`) so that filtering doesn't change it. `polar` is `midnightSun` or `polarNight` when the sun doesn't cross the horizon on the city's current date (not merely because the city is inside a polar circle); the day length is then 1440 or 0 minutes, and the previous or next sunrise or sunset is null when it's more than a day away. The working day comes from User Configuration (`workingDay` in `lib/time.js`): by default asleep 22:00–7:00, morning to 9:00, working to 17:00, then evening. The weekend comes from the city's country code (`weekendDays`), using the Unicode CLDR data that ships with macOS, read through `Intl.Locale`'s week info: Friday and Saturday for Israel, Sunday alone for India, Thursday and Friday for Afghanistan. It already has the UAE's 2022 move to Saturday and Sunday, and updates with macOS. A city without a country code (Vatican City) gets Saturday and Sunday. It's the country's official weekend, which has limits: it can't differ by region (a few Malaysian states take Friday and Saturday), CLDR is wrong for some countries (Brunei's weekend is Friday and Sunday, but CLDR has Saturday and Sunday), and practice can differ from law (India's offices often take Saturday off too). Public holidays and China's shifted working days aren't covered; macOS has no data for them (see [Feature ideas](#feature-ideas)). If a wrong weekend matters, an override keyed by Clock's city identifier would handle even the regional cases.

The sun values come from the NOAA solar position algorithm (after Meeus): about 50 lines of plain JavaScript, accurate to about a minute, and offline. Near the poles the sunrise equation has no solution on some days; that's 24-hour daylight or darkness, with no sunrise or sunset to count down to and no day length change.

### Results layout

Each mode answers one question, and a result's icon and title answer it. Clock mode answers "what's it like there?", so its icon shows the sky. Meeting mode answers "does this time suit them?", so its icon shows the working status. The rest of a city's properties are behind a modifier and in the detail view rather than in the subtitle. Both modes are built; ⌥ and ⌘ aren't yet.

#### Clock mode

At 10:33 PM on a Thursday in Auckland (sun times approximate):

```
[night]      10:33 PM • Auckland • 🇳🇿
             🏠 (UTC+13) | New Zealand | ☀︎↑ 5:59 AM  ☀︎↓ 8:14 PM
[night]      8:33 PM • Canberra • 🇦🇺
             −2 hrs (UTC+11) | Australia | ☀︎↑ 5:46 AM  ☀︎↓ 7:52 PM
[night]      1:33 AM • Los Angeles • 🇺🇸
             −21 hrs (UTC−8) | USA | ☀︎↑ 6:41 AM  ☀︎↓ 4:46 PM
[night]      4:33 AM • New York • 🇺🇸
             −18 hrs (UTC−5) | USA | ☀︎↑ 6:48 AM  ☀︎↓ 4:34 PM
[morning]    9:33 AM • London • 🇬🇧
             −13 hrs (UTC) | UK | ☀︎↑ 7:27 AM  ☀︎↓ 4:05 PM
```

- **Title:** the time, "Yesterday" or "Tomorrow" when the city's date differs from the Mac's ("11:33 PM Yesterday", or the weekday when it's two days away), " • ", then the city. The time comes first because it's the answer, and that way the times start in a column, which city names of different lengths would break. In 12-hour time, one-digit hours aren't padded: padding them to line up with two-digit hours looked wonky in Alfred's proportional font. 24-hour time pads them ("09:05"), as is usual for it. Times have an ordinary space before AM/PM; the system formatter's narrow no-break space (U+202F) is too narrow to see in Alfred's font. The country's flag comes last, after another " • ": in the subtitle it was too small to read. A city without a country code (Vatican City) has no flag.
- **Subtitle:** offset from local (UTC offset) | country | today's sunrise and sunset in the city, as "☀↑ 7:27 AM  ☀↓ 4:05 PM". The ☀ has the text variation selector (U+FE0E) so it's drawn as a symbol, not an emoji; Clock's own sunrise and sunset icons are SF Symbols, which aren't in the system font, so they can't go in text (the detail view has them, as images). The offset comes first so that it starts in a column, like the times. Parts are divided by " | " rather than a dot, which looked poor before a minus sign. The local city shows 🏠 in place of the offset from local, still followed by its UTC offset. During polar day or night, "Midnight sun" or "Polar night" replaces the sun times. Working status is left out: the time already says it's evening.
- **Clock change:** when one is within 7 days, it replaces the sun times, e.g. "−12 hrs (UTC+1) | UK | Clocks go back Sun (−1h)".
- **Icon:** the [phase of the day](#phases-of-the-day).

#### Meeting mode

`wcc 8am` at the same moment, which is 8am on Friday in Auckland:

```
[morning]    8:00 AM Friday • Auckland • 🇳🇿
             🏠 | New Zealand | Early morning | work in 1h
[asleep]     6:00 AM Friday • Canberra • 🇦🇺
             Australia | Asleep | work in 3h
[working]    11:00 AM Thursday • Los Angeles • 🇺🇸
             USA | Working | 6h left
[working]    2:00 PM Thursday • New York • 🇺🇸
             USA | Working | 3h left
[evening]    7:00 PM Thursday • London • 🇬🇧
             UK | Evening | 2h after work
```

- **Title:** as in clock mode, but always with the full weekday instead of "Yesterday" or "Tomorrow", since crossing into another day is the main risk when planning a meeting.
- **Subtitle:** country | working status | how far into or out of the working day, for sliding a meeting by an hour or two. There's no offset, since the converted times already show it. The local city's subtitle starts with 🏠, as in clock mode.
- **Clock change:** when one falls between now and the typed time, it replaces the working day detail, e.g. "UK | Evening | Clocks go back Sun (−1h)". The converted time is already right; the note explains why it differs from what today's offset suggests, and warns that a regular meeting's offset is about to change. It's shown when the city's UTC offset at the typed time differs from now, naming the last change before the typed time, so changes that cancel out (`+8800`, a year ahead) show nothing. The day is named from now, since the change falls between now and the typed time: "today", "tomorrow", a weekday within 6 days, otherwise a date ("Clocks go forward 28 Mar (+1h)"). For a relative time in the past, it's past tense: "Clocks went forward yesterday (+1h)".
- **Icon:** the [working status](#working-statuses).

#### Switching modes

The mode follows from the query (a time gives meeting mode, anything else clock mode, now), but either mode can show either moment, for seeing the other mode's answer without changing the time:

- **Meeting mode now:** `wcc +` (a relative time with no amount is `+0`, see [Time input](#time-input)), or `wcc + lon` to narrow it.
- **The other mode for the same moment:** a `-` at the end of the query, as a word of its own (`wcc 3pm London -`, `wcc lon -`), switches to the other mode. It's a switch rather than "clock mode", so `wcc -`, the relative time `-0`, means the same either way: meeting mode now. Needing a space before it keeps a hyphen in a city's name from switching (`readModeSwitch` in `lib/time.js`).

Clock mode at a typed time is laid out as it is now, at that moment, with two differences. The title has the full weekday, as in meeting mode, since "Tomorrow" from the Mac's date at a typed time reads as from today. The clock change is the one between now and the typed time, named from now, as in meeting mode, which explains why the offsets differ from today's; a change within a week of the typed time, named from it ("tomorrow"), would read as from today too. Meeting mode now is meeting mode at `+0`, so it has no clock change to show (none falls between now and now), even when one is within a week.

The mode and the moment are separate from there on: the moment (now or a typed time) sets the times, whether the results rerun, the clock change, and the detail view's top line; the mode sets the title's icon and subtitle, and the detail view's tile and sun details (see [Detail views](#detail-views)).

#### Icon states

##### Phases of the day

Clock mode's icons. A phase is a range of the sun's elevation, split by whether the sun is rising (before solar noon) or setting (after), so dawn and dusk differ. The hours a phase covers depend on the city's latitude and the season. Morning and afternoon split at solar noon rather than 12:00, since the icon pictures the sky; with daylight saving, solar noon can be near 1:30 PM.

| Phase       | Sun elevation                | Sun     | Word      |
| ----------- | ---------------------------- | ------- | --------- |
| `night`     | Below −6°                    | Either  | Night     |
| `dawn`      | −6° to −0.833° (the horizon) | Rising  | Dawn      |
| `sunrise`   | −0.833° to 6°                | Rising  | Sunrise   |
| `morning`   | Above 6°                     | Rising  | Morning   |
| `afternoon` | Above 6°                     | Setting | Afternoon |
| `sunset`    | 6° to −0.833°                | Setting | Sunset    |
| `dusk`      | −0.833° to −6°               | Setting | Dusk      |

The phases are defined in one list, `DAY_PHASES` in `lib/sun.js`: each has its code, word, elevation range and range of hours from solar noon (−12 to 0 rising, 0 to 12 setting), and the first that matches wins. Changing a boundary or adding a phase (a midday within an hour of noon, say, listed before morning and afternoon) only touches that list, plus an icon for a new phase.

Every phase's icon is the same scene, so the set reads as one sequence: a rounded tile of sky over a sea, with the horizon at a fixed height and the sun along an arc. It's on the left while rising and on the right while setting, so the sun's place alone says which, even at 16px. It's high in the morning and afternoon, half sunk at sunrise and sunset, and below the horizon at dawn and dusk, where only its glow shows, on its side. Night has a crescent moon and a few stars instead. The sky is a vertical gradient in the phase's colours, with a radial glow around the sun, and the sun or moon has a soft-edged streak of reflection on the water below it. The finish is a faint sheen over the top half, a hint of the workflow's glossy icon, and a thin light edge so the dark tiles stand out on a dark theme. Each icon has at most those few elements, so it still reads at Alfred's result size; clouds, a drawn sun path or more stars would turn to noise there.

Polar day and night have no phases of their own: the polar night's noon sun can reach dawn, and the midnight sun can be in sunset around midnight, so the icon follows the sun and the subtitle says "Midnight sun" or "Polar night". The finer elevation bands (golden hour, the three twilights) stay as the daylight state, named in the detail view beside the sun's elevation.

##### Working statuses

Meeting mode's icons. The hours are the city's local time, shown here with the default working day; the start and end of work come from User Configuration (see [Configuration](#configuration)). The colours are a traffic light for scanning which cities a time suits, with orange between amber and red for the evening, and a royal blue for the weekend, as strong as the working green, with a hue between the phases' sky blues and the violet of dawn and dusk.

| Status    | Local hours                                         | Icon              | Word          | Detail                                                                  |
| --------- | --------------------------------------------------- | ----------------- | ------------- | ----------------------------------------------------------------------- |
| `morning` | 7:00–9:00                                           | Amber, coffee cup | Early morning | Until work starts: "work in 1h"                                         |
| `working` | 9:00–17:00                                          | Green, briefcase  | Working       | Until work ends: "3h left"                                              |
| `evening` | 17:00–22:00                                         | Orange, lamp      | Evening       | Since work ended: "2h after work"                                       |
| `asleep`  | 22:00–7:00                                          | Red, bed          | Asleep        | Until work starts: "work in 3h"                                         |
| `weekend` | The country's weekend days, except the asleep hours | Blue, umbrella    | Weekend       | Until work starts: "work Mon", or "work in 18h" on the last weekend day |

When weekend days come before the next start of work, the detail names the day work starts instead of counting the hours: "work Mon" on a Friday night (asleep) or a Saturday afternoon (weekend), "work Sun" in Israel. Once the next start of work is the following morning, it counts the hours again: "work in 18h" on a Sunday afternoon.

Every status's icon is the phases' tile, with the same thin light edge, so the two sets look like one family, but no sheen: on a flat colour it reads as glossy plastic. Rather than a scene, it's filled with the status's colour, lighter at the top by the same step in OKLab lightness for every status, keeping the hue. OKLab is built so that the same step looks about as strong in any colour; gradients picked by eye between two colours came out uneven, with amber's barely visible, as most of its change was a shift in hue to orange. The asleep red has a smaller step (a `gradient` of its own in `LOOKS`): a saturated red looks lighter than OKLab measures, so at the same step its gradient stood out, its top reading as coral. In the middle is a white symbol with a soft shadow: a coffee cup with steam, a briefcase, a table lamp, someone asleep in bed (a head by the headboard and a body under the covers, kept plain so it reads at 16px, with rising Zs as in 💤), and a beach umbrella on a tilt, centred by its bounds. Having no horizon or sky keeps a status from being read as a phase, even at 16px. The evening is orange rather than the early morning's amber, so the two differ by more than their symbols, and amber, orange and red run through the day; it stays clear of the purples of the sunset and dusk phases. The weekend's symbol is an umbrella rather than a deckchair, which turned into a stick figure at Alfred's result size.

#### Durations

- **Offsets from local:** whole hours spelled out, so they're closer in length to offsets with minutes: "+11 hrs", "−1 hr", "±0 hrs"; otherwise hours and minutes: "−7h 15m", "+15m". Clock change shifts stay short: "(−1h)".
- **Time since or until sunrise or sunset** (detail view): to the nearest hour from an hour away ("Sunset in 2h", "Sunrise 5h ago"), and in minutes under an hour ("Sunset in 41m").
- **Working day details:** exact hours and minutes ("2h 30m left", "work in 1h"), since they decide whether a meeting fits. At the end of the working day itself, "work just ended" rather than "0m after work".

#### More details

- **⌃ (held):** the subtitle swaps to the city's time zone in full, the same in both modes and the same as the detail view's time zone line: its identifier, name, abbreviation and UTC offset at the moment shown, e.g. "Pacific/Auckland • New Zealand Daylight Time (NZDT) • UTC+13" (`formatZoneLine` in `lib/format.js`). The other mode's subtitle is a `+` or `-` away (see [Switching modes](#switching-modes)), so ⌃ doesn't repeat it.
- **↩:** shows the city's inline view, its detail view inside Alfred, and **⌘↩** opens its detail window, "Open Auckland in its own window" (see [Detail views](#detail-views)). In the inline view, ⎋ goes back to the results and ↩ or ⌘↩ opens the detail window (see [Keys](#keys)). At a typed time, the view shows the city at that time.
- **⌥↩:** opens Clock on its World Clock tab, to edit the list (see [Opening Clock](#opening-clock)). Its subtitle is "Edit cities in Clock app". It's the same for every city, and only on city results: the messages for when the list can't be loaded keep ⌥ inert.
- **⌘C and Large Type (⌘L):** the city's time, weekday and name as a line that makes sense once pasted, "2:00 PM Thursday in New York", in both modes (`copyText` in `lib/format.js`). Universal Actions get the city's name.
- **Configurable keys:** these are the defaults; each action's key is set in the configuration (see [Action keys](#action-keys)).
- **`rerun`:** the results rerun now and at a relative time, so times and countdowns stay current while Alfred is open: just after the next minute starts, when the times change, or in 5 seconds (Alfred's longest `rerun`) if that's sooner (`rerunSeconds` in `results.js`), about 13 runs a minute. A run takes about 0.1s.

The icons are image files in `icons/`, since Alfred's item icons are paths: 12 PNGs (7 phases, 5 working statuses), drawn by JXA scripts, so they can be regenerated from code. A phase's icon is `icons/phase-<phase>.png`, and a working status's `icons/status-<status>.png`, all 256px (the detail view's tile is 88pt, 176px on Retina).

The phases' icons come from `resources/make-phase-icons.js` (run from the workflow folder), which draws one for each phase in `DAY_PHASES`, with each phase's colours and the sun's place in its `LOOKS` and the tile's finish (the sheen's and edge's opacity) in `FINISH`, and refuses to run if a phase has none. It builds each icon as SVG and has `NSImage` draw it to a PNG: CoreSVG renders the gradients, clipping, masks and Gaussian blur the scene needs, which in AppKit alone would mean piecing gradients together stop by stop. CoreSVG's SVG support is partial, so check what it draws rather than a browser: it ignores separate horizontal and vertical blur amounts (logging "Different radii for gaussian blur not supported"; run with `CORESVG_VERBOSE=1` to see its messages), and placed the reflection's radial gradient differently from a browser, so the reflection uses a linear gradient in user space. Given a folder as its argument, the script also writes each icon's SVG there.

The working statuses' icons come from `resources/make-status-icons.js` (run from the workflow folder), which draws one for each status in `WORKING_STATUS_WORDS` (in `lib/format.js`), with each status's colour and symbol in its `LOOKS`, the symbols' shapes in `SYMBOLS`, and the tile's finish in `FINISH` (the sheen and edge as for the phases, the gradient's lightness step, and the symbol's shadow), and refuses to run if a status has no look. It builds the SVG and draws it as the phases' script does, and also writes the SVGs to a folder given as its argument. A symbol's cut-out details (the briefcase's band and clasp, the umbrella's ribs) are drawn over it in the tile's own gradient, set in user space so it lines up with the tile behind, rather than cut out with a mask: CoreSVG drew a mask's curves jagged.

The sunrise and sunset symbols in the detail view's sun times come from `resources/make-sun-symbols.js` (run from the workflow folder), which draws the SF Symbols `sunrise.fill` and `sunset.fill` with AppKit's palette rendering, the arrow and horizon in `SUN_ARROW_COLOUR` and the sun in `SUN_SYMBOL_COLOUR` (in `lib/panel.js`), at the times' font size, at 3×, on a canvas of the symbol's own size, so they sit in the view as the symbol would. It stops if that size isn't `SUN_SYMBOL_SIZE`, the image views' size. Run it after changing those colours or the times' size.

### Time input

Alfred reruns the script on every keystroke, so input is often partly typed: it resolves as soon as it's unambiguous, and not before. `readTypedTime` (in `lib/time.js`) reads it and works out the moment it means; its comment lists the results, including `incomplete` (could still become a time), `invalid` (can't) and `unknownCity`.

```
3                      03:00 (24-hour when there's no am/pm)
3:2                    doesn't resolve (minutes incomplete)
3:25                   03:25
3:25p                  15:25
15:30                  15:30
10:23PM                22:23
11 AM                  11:00
0, 0am, 12am, 00:00    00:00, the start of the day
12:00 mon              12:00 Monday
8am t                  doesn't resolve (Tuesday or Thursday)
8am tu                 08:00 Tuesday
13:35 Weds             13:35 Wednesday
```

Rules:

- Hours are 0–23 without am/pm, and 0–12 with it. `a`, `am`, `p` or `pm`, in any case, with or without a space. 12am is midnight and 12pm is noon.
- Minutes are two digits after a colon.
- Midnight is always the start of a day: `0:00 fri` is the start of Friday.
- A day is any prefix of a day name that matches only one day (`m`, `tu`, `w`, `th`, `f`, `sa`, `su` and longer), plus `weds`, in any case.
- The time is always its next occurrence, now or later, with or without a day: on a Monday at 11am, `12:00 mon` is today at noon; at 1pm it's next Monday. A time in the current minute counts as now: at 3:00:27pm, `3pm` is today.
- A city after the time, or after the day, reads the time in that city's zone: `9am London`, `12:00 mon London`. It's matched as a city search is, and resolves once the cities it matches all keep the same time (`new zealand` matches Auckland and Wellington); `lon` (London, Longyearbyen) doesn't resolve yet. Text that matches no city is `unknownCity`.
- The word after the time is read as a day if it can be one, so a city starting with a day's prefix needs enough letters to rule the day out: `9am sa` doesn't resolve (Saturday or Sunday), `9am san` is a city. Likewise a lone `a` or `p` after a space is am or pm: `3 a` is 3am until `3 au` makes it Auckland.
- When the clocks go back and a time happens twice, it's the next of the two. When they go forward past it, it's read with the offset from before the change, as calendar apps do: `2:30` when clocks go forward at 2am is the moment they show 3:30.
- No named times (`midnight`, `noon`): numbers only, so a time is simply any query starting with a digit, `+` or `-`.
- A `-` at the end, after a space, isn't part of the time: it switches the mode (see [Switching modes](#switching-modes)). It's removed before the rest is read, so `9am London -` reads `9am London`.

A time can also be relative to now, starting with `+` (later) or `-` (earlier):

```
+, -                   now
+ lon                  now, narrowed to London and Longyearbyen
+5, +5h                5 hours from now
+90m                   90 minutes from now
+1:30                  1 hour 30 minutes from now
+1:3                   doesn't resolve (minutes incomplete)
-3                     3 hours ago
```

Rules:

- A number alone, or with `h`, is hours; with `m`, it's minutes; `H:MM` is hours and minutes. Units in any case.
- A sign alone is now (`+0`), which shows meeting mode now and keeps typing `+5` from passing through "Keep typing…". `+lon`, with no space, can't be read.
- `−` (U+2212) is accepted as well as `-`.
- The result is exactly that far from now, not rounded: at 10:33, `+5` is 15:33.
- It goes up to 9999 hours (about 14 months) either way, in any unit (`MAX_RELATIVE_HOURS` in `lib/time.js`). Without a limit, a large enough amount makes an invalid date, which stops the script with no results, and well before that, finding the clock changes in between for every city takes longer than the second between reruns (about 2 seconds at 1,100 years).
- Relative times are the one way to reach the past, for "what time was it there when they sent that?".
- A relative time is the same moment everywhere, so it takes no day name and needs no city to anchor it. Text after it narrows the list instead, as a city search does (`wcc +5 new`).

Input that doesn't give a moment shows a single result in place of the cities (`typedTimeMessage` in `results.js`), since the cities at any other time would mislead (`3:2` showing 03:00, or the current time):

- **Not resolved yet** (`3:2`, `8am t`, `9am lon`): "Keep typing…", with the input as the subtitle. It's usually only seen briefly, since the script waits for typing to pause.
- **Can't become valid by typing more** (`25:00`, `13pm`, `3:75`): "Can't read that time", with examples of times it can read.
- **A relative time beyond the limit** (`+10000`, `-600000m`): "Too much!", with the limit. Typing more digits keeps it, so it says why there are no cities.
- **Text after the time that matches no city** (`9am xyz`): "No city matches “xyz”".

### Configuration

Options for the workflow's User Configuration (saved to the gitignored `prefs.plist`). So far there are:

- The keyword (`keyword`, default `wcc`).
- "Show home city" (`show_home_city`, on by default): whether the results include the local city (see [Design](#design)), for keeping your own city in Clock without it in the workflow, where you know its time. When it's off, `results.js` leaves it out everywhere (`showHomeCity`): both modes, and searches for it. It's still the local city, so the offsets and day labels of the others don't change, and a typed time can still be anchored to it (`9am Auckland`), as typed times are read against Clock's whole list. When it's the only city in Clock, the result is "No other cities in Clock". Other cities in the Mac's zone stay (Wellington, when Auckland is the local city): they're cities you added, and only one is the local one.
- "Home city" text field (`home_city`, empty by default; the "Show home city" checkbox sits under it, with no label of its own): which city is the local city when several have the Mac's time (see [Design](#design)), matched to its name or unlocalized name in Clock, ignoring case and accents (`isCityNamed` in `lib/cities.js`). It's used only while that city keeps the same time as the Mac, so it can pick Wellington over Auckland, or make Vatican City home for a Mac in Paris, but can't hold a home city that the Mac has left. A name that isn't in Clock is ignored.
- "Sort by time zone" (`sort_by_time_zone`): "Off" (`off`, the default, Clock's order), "Ascending" (`ascending`) or "Descending" (`descending`). It sorts by each city's UTC offset at the moment the results show (`sortedByTimeZone` in `results.js`), so at a typed time a clock change between now and then is taken into account. Ascending puts the furthest west first, whose local time is earliest, so the times read in order. Cities with the same offset keep Clock's order in either direction. It applies in both modes and after filtering.
- "Download city thumbnails" (`download_thumbnails`, on by default), which fetches the detail view's city pictures from Wikimedia (see [City pictures](#city-pictures)).
- "Custom pictures" (`picture_overrides`), a text area of `City: URL` lines giving a city a picture of the user's choosing (see [Custom pictures](#city-pictures)).
- The key for each of a city result's actions: show the detail view (↩), open the detail window (⌘), edit cities in Clock (⌥) and show the alternative details (⌃ held). See [Action keys](#action-keys).
- "Time format" (`time_format`): "System" (`system`, the default, the Mac's setting), "12-hour" (`12`) or "24-hour" (`24`), for every time the workflow shows, in the results and the detail views. `formatTime` in `lib/format.js` formats every time, so it's the only place that reads it (`timeFormat`): the Mac's setting is `NSDateFormatter`'s short time style, and the overrides are the localized templates `hmma` ("9:35 PM") and `HHmm` ("21:35", "09:05"). The Mac's locale applies the Mac's 24-hour setting to any format, templates included (tested: with it on, `hmma` gave "20:58"), so the overrides use a locale made from its identifier, which leaves the setting out; the locale still decides the rest (Japanese 24-hour time has no padding, "9:05"). The detail views follow it too (see the note on the views below).
- "Working day start time" (`work_start`, 5:30 AM to 11:30 AM in half hours, default 9:00 AM) and "Working day end time" (`work_end`, 12:30 PM to 9:30 PM, default 5:00 PM): the working day behind the [working statuses](#working-statuses), in each city's local time. Values are "HH:MM" (`hourOfDay` in `lib/time.js`); an unreadable one is the default, and a start that isn't before the end makes both the defaults. The waking and sleeping hours (7:00 and 22:00) don't move with the working day, as asleep is the night wherever work falls; "morning" is from waking until work starts and "evening" from the end of work until sleeping. They'd only move if work started before waking or ended after sleeping, which the pickers don't offer.
- The detail window's look, the same options as Now Playing's: window buttons (`window_buttons`, on by default: the buttons over a transparent title bar; off: a borderless window), corner radius (`corner_radius`, 0–32, default 16, for the borderless window only) and transparency (`transparency`, 0–100, default 45, how much the panel's tint lets the window's blur through). `panel.zsh` builds them into the window's layout when it opens (see [The layout](#the-layout)), so a change takes effect in a detail window the next time it opens. The inline view takes none of them: it's inside Alfred's window, and keeps the default tint. Their wording and settings are shared with Now Playing, in the repo's `shared/userconfig/window.json`: change them there and run `bin/wf sync-config`, not in Alfred (see [Shared User Configuration](../../README.md#shared-user-configuration)). The defaults in `panel.zsh` match the shared ones.

The detail views' pulse doesn't get the workflow's variables, so `results.js` saves the values of those their text depends on (`VIEW_SETTINGS` in `lib/detail.js`: the time format and the working day) in `panels/shown-time.json` with the time its results show, and the pulse gives them to `environmentValue` (`useSavedSettings` in `lib/cities.js`). A view follows a change the next time the keyword is used.

### Language

The workflow's own text is in English: its words and sentences, and the weekdays, dates and time zone names it puts into them ("Clocks go back 1 hour on Sunday", "Central European Summer Time"). Those names come from formatters with an English locale for a region (`englishLocale` in `lib/format.js`): the Mac's region for weekdays and dates, so a French Mac gets "Sunday 29 March", in the order English takes in France, and the city's country for zone names (see [What it shows](#what-it-shows)). Times follow the Mac's locale, as the "System" time format takes the Mac's 24-hour setting from it, so a Japanese Mac with 12-hour time shows "午後2:05". City and country names are as Clock shows them, in Clock's language. Typed times are read in English only (`fri`, `3pm`).

The workflow isn't translated. That would take a strings table per language, with placeholders for word order and plural rules, localised weekday and AM/PM words in typed times, and translators to keep each language current. The keyword, the Script Filter's text, the User Configuration labels and the readme would stay in English, as Alfred keeps one copy of each.

## How it works

### Code layout

- `results.js`: the Script Filter. Loads the files in `lib/`, chooses the mode from the query, and turns the results into Alfred's JSON, including the messages for when the list can't be loaded.
- `lib/cities.js`: reading Clock's city list, and matching cities against a query.
- `lib/time.js`: time zone calculations, and reading typed times.
- `lib/sun.js`: the sun's position, sunrise and sunset, the daylight state, and the phases of the day.
- `lib/format.js`: turning those values into text: times, offsets, durations, flags, short country names, and each city result's title and subtitle, and the detail view's text (whose time zone line is also the ⌃ subtitle).
- `icons/`: result icons (see [More details](#more-details)).
- `icon.png`: the workflow's icon. `resources/icon.png` is its 4096px original, and `appicon.png` the detail view's app icon made from it (see [The layout](#the-layout)). The original came from an AI image tool, which exports tiles over a faint grey haze (alpha about 11 of 255) that shows as a lighter square around the icon on a dark background; the repo's `bin/dehaze` removes it in place (see [Now Playing's developer notes](../../release/now-playing/DEVELOPMENT.md#app-icon-and-name)), and the original has been through it. `icon.png` is the original scaled down and set to 72 DPI, so it shows at 512pt. Both icons are compressed, but not with TinyPNG: it reduces an image to a 256-colour palette without dithering, which leaves visible banding in this icon's gradients. `icon.png` is compressed losslessly with `oxipng` (about 280 KB). `appicon.png` is reduced to 256 colours with `pngquant`, whose default dithering keeps the gradients smooth (about 60 KB), as it's only seen small in ⌘-Tab and the Dock. Both tools are in Homebrew (`brew install oxipng pngquant`) and only needed when the icon changes. After changing the original, from the workflow folder:

  ```zsh
  ../../bin/dehaze resources/icon.png
  sips -Z 512 -s dpiWidth 72 -s dpiHeight 72 resources/icon.png --out icon.png
  oxipng -o max -Z --strip safe icon.png
  ../../bin/make-appicon resources/icon.png appicon.png
  pngquant --speed 1 --force --ext .png appicon.png
  ```
- `lib/detail.js`, `lib/panel.js`, `panel.zsh` and `detail.js`: the detail view (see [Detail views](#detail-views)).
- `lib/pictures.js`, `fetch-pictures.zsh` and `fetch-pictures.js`: the cache of city pictures, and the fetcher that fills it (see [City pictures](#city-pictures)).
- `open-clock.applescript`: ⌥↩, opening Clock on its World Clock tab (see [Opening Clock](#opening-clock)). AppleScript rather than JXA, because JXA can't press a menu item.
- `place-window.sh` and `place-window.js`: put a detail window back on the screen it was left on (see **Window positions** under [The layout](#the-layout)). Copies of the repo's shared scripts: edit them in `shared/scripts/` (see [Shared scripts](../../README.md#shared-scripts)).

JXA has no `import`, and `Library()` only loads from `~/Library/Script Libraries`, which a workflow can't ship in. So `results.js` reads each `lib/` file and runs it with an indirect `eval` (`(0, eval)(source)`), which runs it in the global scope. Each file's top-level functions become globals, available to `results.js` and the other files; its top-level `const` and `let` stay private to it. The catches:

- All functions share one namespace, and a name defined twice silently resolves to the later file's. Name functions for what they do on their own (`matchesCity`, not `matches`).
- An error's line number is within its file, but the error doesn't say which file.
- `lib/` paths are relative to the working directory. Alfred runs scripts from the workflow folder; when running `results.js` by hand, do the same.

### Detail views

A city's detail view is an Alfred UI built from `lib/panel.js`, in two versions, opened by two Alfred UI objects that differ only in their launch mode, which is a setting of the object, not of `ui.json`. "Detail view" covers both; the code names the launches `inline` and `window` (`detail_launch`, and the package and layout names).

- **The inline view (↩):** "Open within Alfred" (`launchmode` 0), stacked (`stackview`), so ⎋ goes back to the results, and ↩ or ⌘↩ (the detail window's key) opens the city's detail window (see [Keys](#keys)). Most of the window settings in `ui.json` (title, `frameautosave`) don't apply here: the view takes the theme's width, and exactly the height in `size` (tested), with the content centred in it, so each variant's height is worked out to fit it (`panelHeight`).
- **The detail window (⌘↩):** "Launch externally" (`launchmode` 1): a window of its own, titled with the city's name, which stays open until closed (Esc, or with the window buttons on, ⌘W or the close button). Each detail window is a separate `Alfred UI` process.

The inline view's object opens the path in the result's arg (`{query}`): the city's inline package, which `results.js` builds before the results are shown (see **Inline packages** under [The layout](#the-layout)). It's reached two ways: straight from the Script Filter's ↩ alone, which is what lets ⎋ go back (see [Keys](#keys)), and from the Conditional that routes the keys' actions (see [Action keys](#action-keys)), for when the inline view is on a modifier. The detail window's object comes after a Run Script running `panel.zsh`, and opens the path it prints; it's reached from the Conditional, and from the inline view's object when the view finishes. The detail window's key adds `detail_launch: window` to the city's variables, as the view's `finish` does, and `panel.zsh` prints nothing without it. `panel.zsh` takes the city from the variables (`detail_slug`, `detail_city`, `detail_clock_change`, `detail_picture_city`; see `detailVariables` in `lib/detail.js` and `clockCityItem` in `results.js`), not its argument. As a result's arg is its package, the city's name is in its `text` and `action`, for ⌘C, Large Type and Universal Actions.

#### Keys

The root view's `shortcuts` differ by version (`panelShortcuts` in `lib/panel.js`):

- **Detail window:** ⎋ runs a `finish` action, which closes it. With the window buttons on, ⌘W closes it too: it's File › Close in the Alfred UI helper's menu bar, not one of the view's shortcuts. The borderless window (window buttons off) has no title bar, and ⌘W doesn't close it, so ⎋ is its only key for closing.
- **Inline view:** ↩ and the detail window's key with ↩ (⌘↩ by default) open the city's detail window. ⎋ is Alfred's, and goes back to the results.

**⎋, back to the results.** Alfred takes ⎋ in the inline view before the view sees it, so a `⎋` shortcut there never runs (tested: the action's script wasn't started). With the object stacked (`stackview`) and the Script Filter connected straight to it, Alfred closes the view and the results are there again, with the query and the selected city as they were, and a second ⎋ closes Alfred (tested). The results keep rerunning throughout, so they're current. Stacking only does that on a direct connection: with anything between the two, the results are gone by the time the view opens, and ⎋ hides Alfred (tested with a Run Script). That's why `results.js` builds every listed city's package, though only one is opened.

Only ↩ alone is connected directly, as an action that reaches a stacked object with an empty arg, which the other keys' would, leaves Alfred's window open unless it activates another app. So with the inline view on a modifier, it opens through the Conditional, and ⎋ hides Alfred. With another action on ↩ alone, its arg is empty and the object shows nothing, and a Hide Alfred utility before the detail window's Run Script and before `open-clock.applescript` closes Alfred's window, which otherwise stayed open when Clock, or the city's window, was already in front (tested). See Scratch'n'Stick's [notes on stacking](../../wip/scratch-n-stick/dev/docs/alfred-ui.md#stacking), and [Alfred requests](../../Alfred%20requests.md).

**↩ and ⌘↩, the detail window.** The same `finish` action on both, with the variable `detail_launch: window`. The inline view's Alfred UI object is connected to the detail window's Run Script, so finishing opens the city's detail window. The city's other variables are still in the stream from its result, as `finish` merges its variables into them. The second shortcut is the detail window's key from the results with ↩: `results.js` gives that key (empty when no key opens the window, or `none` when ↩ alone does) to `inlinePackages`, which builds it into the inline view's variant (`inline-1-0-cmd.json`), so ⌥↩ or ⌃↩ when the key is ⌥ or ⌃, and nothing beyond ↩ when there's no modifier.

↩ and ⎋ are tested in Alfred, in the results and in the view, with each of the three actions on ↩ alone.

#### What it shows

From the top, in clock mode, now:

- **How far its time is from yours:** "11 hours ahead of you", "7 hours 30 minutes behind you", "Same time as you", or "🏠 Your time zone" for the local city.
- **The city:** its picture at the left (see [City pictures](#city-pictures)), then the city, country, time and date, and its flag at the top right.
- **The time zone:** its identifier (with spaces for underscores: "America/New York"), name, abbreviation and UTC offset, e.g. "Pacific/Auckland • New Zealand Daylight Time (NZDT) • UTC+13", and below it, in amber, a clock change within the next 7 days (`isSoonClockChange` in `lib/time.js`, the same rule as the results'), e.g. "Clocks go back 1 hour in 3 days, on Sunday".
- **The sun:** a tile, the [phase of the day](#phases-of-the-day) icon, beside today's sunrise and sunset, each with the Clock app's symbol for it (`sunrise.fill` and `sunset.fill`), the sun in amber and the arrow and horizon in white ("Midnight sun" or "Polar night" in their place), the sun's elevation (with the daylight state at golden hour and in the twilights), and the day length with its change.

At a typed time, in either mode, the view shows the city at that time instead of now, and the top line says which time that is: "When it's 9:00 AM Monday in London, UK…", "…for you…" for a time in the Mac's zone (not "here", which could be read as the city shown), "In 3 hours, at 3:18 PM Sunday for you…" for a relative time, which keeps moving with the clock, as in the results, or "Now, at 3:18 PM Sunday for you…" for meeting mode now (`+`). The clock change shown is the one between now and the typed time, however far, as in the results (`detailClockChange`). A detail window outlives the query that opened it, so the top line keeps one showing a typed time from passing for the time now.

In meeting mode, the tile is the [working status](#working-statuses) icon, and the elevation and day length give way to the working day detail, e.g. "Work ends in 7h 15m", and the nearest sunrise or sunset at that time, e.g. "Sunset 2h ago" (nothing during polar day or night, which the sun times line names), for whether it's dark there.

**Every view follows the results.** The two modes share one layout, filling the same components with different text, so a city has one detail window, and every open view shows what Alfred's results show: their moment and their mode, switching within a second of the query changing while it's being typed (tested), and within about 5 seconds after a quiet spell (see "The pulse" in [The layout](#the-layout)). `results.js` saves the time its results show to `panels/shown-time.json` in the cache whenever the query gives a moment (`saveShownTime` in `lib/detail.js`), with their mode and the settings the views use: `"typed": null` for now, or the typed time as `savedTypedTime` keeps it, and `"meeting"`, true in meeting mode. Meeting mode now saves `+0` as its typed time. A relative time is kept as minutes from now, so it keeps moving with the clock and the file doesn't change from one rerun to the next. It's only written when it changes, and not while a typed time is incomplete or unreadable ("Keep typing…"), so views keep the last time until the query gives another. Each pulse reads it. After Alfred closes, views keep the last time its results showed, until the keyword is next used.

Zone names come from the formatter in English, with the city's country as the region (`en_IN` for Kolkata; see [Language](#language)), since it only gives the abbreviations common in its locale's region: with `en_NZ`, New York has no "EST" and Kolkata no "IST". An abbreviation that's only an offset ("GMT+5:45") is left out, and London in winter, which has no name of its own, takes GMT's ("Greenwich Mean Time (GMT)"). See `formatZoneLine` in `lib/format.js`.

#### The layout

`lib/panel.js` holds the view's look as constants at the top (colours, spacing, sizes, fonts), and `panelUi` turns them into `ui.json`. The detail window is set up as Now Playing's: `blur`, the `dark` appearance, and a tint, `rgb(18, 18, 20, alpha)`, whose alpha is (100 − transparency) ÷ 100 (`panelTint`). With the window buttons preference on, it has the window buttons over a transparent title bar, and space for them above the content (`WINDOW_BUTTONS_INSET`); off, it's `borderless` (the title bar settings are then ignored), with the corner radius preference as its `cornerradius`, and no space at the top. The inline view has the default tint (transparency 45, `INLINE_TRANSPARENCY`). Colours are explicit rather than the system's label colours, since the inline view takes the theme's appearance, which may be light, while its background is dark.

**Variants.** Alfred UI can't add or remove a line once the view is laid out: a hidden component, or a label with no text, still takes its space (tested). So what's in the layout is decided when the view opens, and each combination has its own variant: the launch, whether there's a picture slot (without one, the city's name and time move to the left), whether there's a clock change line, and for a detail window its preferences (see [Configuration](#configuration)). `results.js` decides the clock change line (`detail_clock_change`), since it has the city's values, and the picture slot (`detail_picture`), from the cache's files as `pictureState` in `lib/pictures.js` reads them (`pictureSlots`), so it's decided in one place. A detail window gets it as of the results' last run, at most a few seconds before ⌘↩. A variant is built into `$alfred_workflow_cache/panels/layouts/`, named `<launch>-<picture>-<clock change>`, then the detail window's key for an inline view (`inline-1-0-cmd.json`) or the window's preferences for a detail window (`window-1-0-buttons-t45.json`, or `window-1-0-r16-t45.json` for a borderless one, as the corner radius only applies there). `results.js` builds an inline view's (`inlinePackages` in `lib/detail.js`) and `panel.zsh` a detail window's, with `detail.js ui …`, when it's missing, at the cost of one `osascript` run per detail window variant used. They're rebuilt only when cleared, after an upgrade (see **Clearing out** below) or by hand: after editing `lib/panel.js`, or the time formats in `lib/format.js` that size the sun times' labels, delete `panels/layouts/` in the cache. During a view's life, the picture can arrive (shown in its slot by the pulse) or turn out to be unavailable (the slot is left blank until the view is next opened); a clock change that comes within 7 days while the view is open is only shown in a view that has the line.

**One package per city's window.** Alfred keeps one window per `.alfredui` path: opening a path that's already open brings its window to the front rather than starting another (tested), keeping the layout it opened with. So `panel.zsh` gives each city a package for its detail window, `$alfred_workflow_cache/panels/<detail_slug>-window.alfredui`, and prints its path. Each city gets one detail window, reopening it brings its window forward, and `frameautosave` (keyed on the path) remembers its position. Since both modes fill the same layout, a detail window can follow the results from one mode to the other (see [Every view follows the results](#what-it-shows)); only a clock change line can be missing, since the window keeps the variant it opened with. The package holds a symlink to `detail.js`, so edits to it reach every city, a symlink to `appicon.png` (see **App icon** below), a symlink to its layout variant, relinked each time it opens (except while its window is open, found with `pgrep` by the package's path, since the pulse sizes the window from it), and `city.json`, the city's record.

**Window positions.** AppKit restores a saved frame only on the active screen, so a detail window left on one display would reopen on whichever was active. So `panel.zsh` runs `place-window.sh` with the package's path before printing it, which moves the window back to the screen it was left on once it opens. It's shared with the repo's other workflows; see [Window positions](../../shared/docs/window-positions.md) for how it works, and that it needs Alfred's Accessibility permission. Only the window's position changes, so the pulse's `resize` is unaffected.

**Inline packages.** The inline view has packages of its own, so opening it doesn't change what a detail window shows, and `results.js` builds them (`inlinePackages` in `lib/detail.js`): every listed city's has to be there before the results are shown, as nothing runs between ↩ and the view (see [Keys](#keys)). A package is `panels/<detail_slug>-<variant>.alfredui` (`20-inline-1-0-cmd.alfredui`): symlinks to its layout variant and to `detail.js`, `city.json`, and `picture-city.json`, the city's record for the picture fetcher (see [City pictures](#city-pictures)). The variant is in the name so that an open view keeps the layout it opened with when the city's variant changes under it, as the pulse reads the layout from the package. The results rerun every few seconds, so a run writes only what has changed: `panels/inline-packages.json` records what each package was written from (its layout, the workflow folder and the two records), and a run with nothing to write reads that file and lists the folder once. Only Clock's cities are listed, so the packages are few, and a run takes 0.12 s with the 12 test cities, with or without them.

**Clearing out.** `results.js` tidies `panels/` on every run, with Clock's whole list, before it builds any package (`updatePanelCache` in `lib/detail.js`). After an upgrade, everything in it but `shown-time.json` is deleted, so the layouts and packages are rebuilt from the new code: `panels/version` records the workflow version (`alfred_workflow_version`) they were made by, and a different one is an upgrade. A release keeps the files' modification times, so the layouts can't be compared with the code's. While a detail window is open, this waits, as the window's pulse sizes it from its layout. Otherwise the packages of cities no longer in Clock are deleted, except an open detail window's, and they leave `inline-packages.json` the next time it's read. Packages for variants no longer used (a changed setting) stay until the next upgrade. Run outside Alfred, with no version, only the cities are tidied.

**App icon.** `panelUi` sets a detail window's `iconpath` in `ui.json` to `appicon.png`, a link in each package to the workflow folder's `appicon.png` (made by `panel.zsh`, like the link to `detail.js`), so the Alfred UI helper shows the workflow's icon in ⌘-Tab, the Dock and window switchers rather than a blank placeholder. A relative `iconpath` is relative to the package. `appicon.png` is the workflow's icon laid out as a macOS app icon (Apple's icon shape and rim lighting, as a tile 824/1024 of a 512px canvas, with the system's drop shadow), built from `resources/icon.png` by the repo's `bin/make-appicon` (see [App icons](../../README.md#app-icons) for how it works, and [Now Playing's developer notes](../../release/now-playing/DEVELOPMENT.md#app-icon-and-name) for the `iconpath` key). The commands to rebuild it after changing the icon are with `icon.png`'s, under [Code layout](#code-layout).

Alfred UI behaviours the layout relies on (tested in a detail window, not all in the inline view):

- A label in a row with an `inline` layout keeps the width of the space it starts with, so text set by the pulse was cut off after a letter. The rows are `border` layouts instead, with the text in the centre region (`stretch: horizontal`), which takes the width the sides leave. The flag, in the right region, has a fixed size for the same reason.
- A view with an `inline` layout centres a child that isn't stretched, so rows are stretched across.
- `resize: fill` on an image view crops the picture to fill the view, keeping its aspect ratio, with the view's `cornerradius`; `fit` letterboxes it.
- With the window buttons, the window opens 32pt (the title bar's height on macOS 26) shorter than the size in `ui.json`, so `panelUi` adds `WINDOW_HEIGHT_ADJUSTMENT` to that detail window's. A borderless window, the inline view, and a `window` JSON Action's `resize` give the size exactly.
- An `update` can change a label's `font`. The label keeps the height it was laid out with, and smaller text sits at its top.
- Insets move a component within its region, but a negative inset is ignored. So the flag is lined up with the top of the city's name (`FLAG_RAISE`) by insetting the picture and text below the top of the row instead.
- `frameautosave` restores a window's saved size over the size in `ui.json`, so a window would keep the size of the variant it first opened with. So the pulse sends a detail window its layout's size with a `resize` on every run (`windowResize` in `detail.js`). Never the inline view, where it would resize Alfred's own window.
- A label holds plain text only, so the sunrise and sunset symbols are image views, in a row with the times (`sunTimesRow`). An image view can show an SF Symbol (`"type": "symbol"`), but Alfred UI's docs give it one tint (`contenttintcolour`) and no rendering mode, so the two-colour symbols are drawn to PNGs, `icons/symbol-sunrise.png` and `icons/symbol-sunset.png` (see below), which the pulse gives the image views, as it does the tile. They're at the times' size, 24pt (`SUN_SYMBOL_SIZE`, as AppKit sizes them), as they'd be inline in text, where a symbol's alignment rect is the font's cap height. The bottom of a symbol's horizon bar sits 1pt below the times' baseline: in text the bar hangs 3.5pt below it (a symbol's baseline is 7.5pt above the bottom of its image, from its alignment rect), which looked too low beside the times, and exactly on it (measured in a screenshot) looked too high, as a thin bar wants a little overshoot. As an inset can only push a component down, the times are lowered (`SUN_TIMES_DROP`, a top inset) rather than the symbols raised, and each symbol's image view has a bottom inset that keeps it exactly the image's height at the top of the row, since an image view fills its row's height and centres its image. The text column beside the tile is centred on the tile's height, so the row's position depends on the column's height. Each time's label has a fixed width (`sunTimeWidth`), the widest time of day in whichever of the time formats is widest (`allTimeFormats`: the Mac's, 12-hour and 24-hour), measured as `fittedFont` measures, so changing the time format, in the workflow or the Mac's settings, doesn't cut the times off in a layout built before, and the layout doesn't depend on the setting. Each symbol and time is in the left region of a border layout, since an inline row wider than its content centred it (tested). The row is stacked with the polar day or night label, since a hidden row would still take its space. The alignment was checked by eye in a detail window and the inline view.
- A `pulse` JSON Action sent by the pulse changes its interval a run late: the gap after the next run, not the next gap (tested twice, with 2.5 and 20 seconds, which also showed fractional and long intervals work). Sending it on every run, even unchanged, doesn't restart the timer or add runs.
- Alfred UI can't fit a window to its content, so `panelHeight` works the height out from the constants, taking a line as 1.22 times its font size (`LINE_HEIGHT`).

**Shrinking to fit.** The labels whose text can be too long for their width shrink until it fits: the city (Amundsen-Scott Station is 22pt rather than 30pt), the country ("Democratic Republic of the Congo"), the date (long in some languages), the top line and the time zone line (Australia/Eucla's is long). Each has a smallest size in `MIN_FONT_SIZES`, below which the text is cut off with an ellipsis as before. The pulse measures the text with AppKit in the system font, which Alfred UI draws it in (within 3pt of screenshots), against the label's width worked out from the constants and whether the view has a picture slot (it looks for one in the package's `ui.json`), and sends the size that fits in each update (`fittedFont` in `lib/panel.js`). The inline view is the theme's width, which the pulse can't see (Alfred keeps it in its synced theme data), so the width is worked out from `WINDOW_WIDTH` there too: with a theme narrower than that, a long name can still be cut off. A shrunk line keeps its full height, so a long city name has a little more space below it.

**The pulse.** `ui.json`'s `pulse` runs `./detail.js` (through the package's link) when the view opens (`now: true`) and again a set time after the previous run ends (`intervalmode: delay`): 1 second while there's something to follow closely, and 5 otherwise, as the text changes on the minute, so a view's minute turns over up to about 5 seconds late. It's fast while the picture is loading, and for 30 seconds after `shown-time.json` changes, so an open detail window keeps up with a query being typed (`pulseIsFast` in `detail.js`). Each run sends the `pulse` back with the interval it wants (`pulseSettings` in `lib/panel.js`). Aiming at the minute, as the results do, isn't possible in one run, because Alfred applies a new interval a run late (see the list above); it would need each view to keep its last interval in a file and predict its next run. It prints a JSON `update` setting each component by `id`, from `detailUpdate` in `lib/detail.js`: the labels' text, the tile's icon, and the picture or its placeholder. Ids the variant doesn't have are ignored. A run takes about 0.06s of CPU (0.4s of wall time, mostly `osascript` starting up). `detail.js` finds the package from its own path (osascript's fourth argument) and the workflow folder by resolving the link, then loads `lib/` from there like `results.js`; the picture cache is `images/`, two folders up from the package. The labels start as a space, so they're laid out a line high, and are filled in by the first pulse; the picture and tile start hidden.

**The city's record.** The pulse describes the city from `city.json` rather than reading Clock's list: `detailVariables` puts the fields `describeCity` reads and `isLocal` on each result as `detail_city`, and `inlinePackages` and `panel.zsh` write them to the package. That spares reading Clock's list on every pulse, which needs Full Disk Access that the `Alfred UI` helper process may not have (untested). An inline view's record is as of the results' last run, and a detail window's as of the last time it was opened.

Notes:

- Alfred's other in-window viewer, the Text View, takes plain text or Markdown only, not HTML. Alfred UI's `webkitview` component renders HTML (`text`, or a URL or file in `src`); it was tried for the inline view and dropped for native components, which size to their content in the inline view (a web view has no height of its own) and can be updated a label at a time.
- New detail windows all open at the default position, on top of each other, until moved.
- When testing with System Events, `key code 36 using command down` reaches Alfred as a plain ↩. Hold ⌘ with `key down command` … `key up command` instead.

### City pictures

A picture of each city, for the detail view. Fetching one takes too long to do when the view opens, so pictures are fetched ahead of time into a cache, by one background process at a time. The detail view shows them at the top left (see [Showing it](#city-pictures)); to see what's been fetched, open the cache folder in Finder (`~/Library/Caches/com.runningwithcrayons.Alfred/Workflow Data/net.smithnz.carl.worldclockcities/images/`).

**Source.** The city's English Wikipedia page image (its article's lead image), with Wikidata's image (P18) as the fallback for a city with none, or whose page image is a flag or map. Editors choose an article's lead image to stand for its subject, so for a city it's usually its best-known sight: the Opera House and Harbour Bridge for Sydney, the Empire State Building for New York, the Hollywood Sign for Los Angeles, Durbar Square for Kathmandu. P18 tends to be a more general view (a skyline from a distance, an aerial shot). A first trial on the 11 cities in Clock on 21 Nov 2026 (not in the repo):

- Wikipedia's page image (`prop=pageimages`, the article's lead image) gives the flag for a city that's also a country (Singapore, Vatican City), and nothing for "New York", which is a disambiguation page ("New York City" works, which is why the article is found by a search rather than by its title).
- Wikidata's image property (P18) of the city's item, fetched as a thumbnail through Commons (`prop=imageinfo`, `iiurlwidth`), gave a photo for all 11, mostly skylines or landmarks, never a flag.
- Wikimedia served 960px-wide thumbnails when asked for 640, 85 KB to 1.1 MB each (PNGs are the large ones).
- A city has to be matched to its article or item: by name alone it fails on ambiguous names. Clock's coordinates pick the right one (see [Fetching](#city-pictures)).

A second trial, on 23 Nov 2026 (not in the repo), compared other ways of getting a city's best-known sight. Ranking the Wikidata items near the city by their number of sitelinks found the Opera House for Sydney, but timed out on the query service for dense cities (New York, London). Ranking nearby Wikipedia articles by page views (`generator=geosearch`, `prop=pageviews`) was quick but noisy: news events (the Lindt Cafe siege, the sinking of the Rainbow Warrior), logos and schools ranked above landmarks. Wikivoyage's banners (P948) are well chosen but 7:1 panoramas, which crop badly to the slot. Image search engines have no free API, and their images come without a licence to credit. Of 10 test cities, the page image was used for 8, and the flag filter (`isPhotograph`) sent Singapore and Vatican City to P18 (Raffles Place, St Peter's Basilica).

The matching by Wikipedia search was then tried on the first 94 of the 582 cities in Clock's database (`CityInfo.db`, alphabetically, Abidjan to Edinburgh; not in the repo). All matched their own article, apart from these:

- Benicia matched Benicia Refinery, as its article has no coordinates in the API. Fixed by `closeByWikidata`.
- Canary Islands, a region in Clock's list, matches the Parliament of the Canary Islands: the islands' own article is more than 50 km from Clock's point. Its custom picture in the setting's default (see [Custom pictures](#city-pictures)) gives it Teide instead.
- Djibouti matches the country's article, whose lead image is its flag, so it gets the country's P18 rather than the city's.

Five lead images were montages (Asmara, Bangui, Belize City, Catanzaro, Chita), which `isPhotograph` sends to P18. Canton matched Guangzhou, its current name, through the search.

**The setting.** A User Configuration checkbox, "Download city thumbnails" (`download_thumbnails`, `1` or `0`), on by default, for anyone who'd rather the workflow made no network requests or kept nothing on disk. Off, no fetcher is started, and `results.js` deletes `images/` and the fetcher's log whenever it finds them, so cached pictures go too. Deleting them is also how open views will find out: the pulse runs in the `Alfred UI` process, which doesn't see the workflow's settings (as Now Playing found), but it does see the picture disappear. A fetcher already running when the setting is turned off notices the cache has gone before its next city and stops; it may save the picture it's fetching, which the next run of `results.js` deletes. Outside Alfred the variable is unset, which counts as on.

**Custom pictures.** A User Configuration text area, "Custom pictures" (`picture_overrides`), gives a city a picture of the user's choosing, for the few the search gets wrong or that have a better-known sight. One city per line, as `City: URL`, split at the first colon (city names have none, URLs do). The city is matched to its name or unlocalized name in Clock, ignoring case and accents. Blank lines, lines starting with `#`, lines that don't parse, and cities not in Clock are quietly ignored; a later line for the same city wins. The default holds two examples, in the short `File:` form, as the text area is only as wide as Alfred's configuration sheet (it has a height, `verticalsize`, 10 lines here, but no width), and full URLs wrap. They also fix two poor pictures: San Francisco (the page image is an aerial view of Alcatraz; it gets the Golden Gate Bridge) and Canary Islands (matched to the Parliament of the Canary Islands, above; it gets Teide). A user who has edited the list and wants these back can use Alfred's "Revert to defaults".

`parsePictureSource` (in `lib/pictures.js`) reads the URL as one of:

- A Wikimedia Commons file (`{ commons }`), the preferred kind, as it comes with its artist and licence for `<slug>.json`: its file page (`https://commons.wikimedia.org/wiki/File:GoldenGateBridge-001.jpg`), a Wikipedia page showing it in the media viewer (`…/wiki/San_Francisco#/media/File:…`), its address on `upload.wikimedia.org` (the original or a thumbnail), or `File:…` alone. Fetched as the automatic pictures are, through Commons' API at 960px.
- Any other `http` or `https` URL (`{ url }`), downloaded as it is, up to 25 MB (`CUSTOM_PICTURE_MOST_BYTES`).
- A `file://` URL, or a path starting with `/` or `~` (`{ path }`), for a picture of the user's own, read where it is (Alfred has Full Disk Access, which the workflow needs anyway). The cache keeps its own copy, so a change to the file isn't seen until its line changes.

Whatever the source, `sips` converts it to a JPEG no wider than 960px, as for the automatic pictures. A custom picture that can't be had (Commons has no such file, the server can't be reached or answers anything but 200, the file doesn't exist, or `sips` can't read it) is logged, and the city gets a picture found as usual, at once, with no retries: a custom picture is usually tried as soon as it's entered, and falling back shows straight away that it didn't work. A failure that might pass (the server briefly down) still falls back, and the custom picture isn't tried again until its line changes. Being offline doesn't lose it: finding the default picture fails too, which stops the fetch with `.backoff` and saves nothing, so the custom picture is tried first next time. A server other than Wikimedia's never sets `.backoff`, as its trouble says nothing about Wikimedia.

`results.js` keeps the cache in step with the setting (`updateOverrides`, called by `updatePictureCache` before it lists `images/`): `images/.overrides.json` records each city's custom picture, by slug, as the cache was made from them, and a city whose entry was added, changed or removed loses its files, so the usual check finds it missing and fetches it again. The file is only written when it changes. Each city's record for the fetcher (`pictureFetchRecord`) carries its custom picture as `override`, so the fetch for a view gets it too. A fetch that started before a change could put back a picture just deleted, so before saving a picture or a `.none`, the fetcher checks the city's entry in `.overrides.json` still matches its record (`overrideIsCurrent`), and saves nothing if not. A consequence: running `fetch-pictures.zsh` directly with an `override` in a city's record saves nothing unless `.overrides.json` has it too.

**The cache.** `$alfred_workflow_cache/images/` (under `override/` while `WCC_CITIES_PLIST` is set; see [The cache for another city list](#the-cache-for-another-city-list)), with each city's files named after its slug (`citySlug` in `lib/cities.js`, Clock's identifier made safe for a file name, which also names its detail view package):

| File              | Meaning                                                                                                                                                                                                                                                                                                                                                                                                          |
| ----------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `<slug>.jpg`      | The picture: a JPEG 960px wide (`PICTURE_WIDTH`), or the original's width when that's smaller. It's moved into place last, with `mv`, so a reader never sees half a file.                                                                                                                                                                                                                                        |
| `<slug>.json`     | Where it came from: the Wikipedia article, its Wikidata item and its distance from Clock's coordinates, the source (Wikipedia's page image or P18), the Commons file page, artist and licence (plain text from Commons' `extmetadata`), and when it was fetched; for a custom picture, its source and the Commons file's credit, the URL or the path. For checking matches now, and crediting the picture later. |
| `<slug>.none`     | No picture found, holding the reason (no item within range, or an item with no image). Its modification time is when to try again, 30 days on (`NONE_RETRY_DAYS`), in case Wikipedia has changed. A `.none` whose modification time has already passed is due at once.                                                                                                                                                                                                                                                                                                              |
| `<slug>.failed`   | A failure particular to the city, such as a reply that isn't JSON, a Wikimedia API error (sent with HTTP 200, as an `error` object in place of results; see `requestJson`), or a download `sips` can't convert. Its modification time is when to retry, and it holds the delay in seconds, which doubles with each failure on the same scale as the backoff.                                                     |
| `.overrides.json` | The custom picture of each city that has one, by slug, as the cache was made from them (see [Custom pictures](#city-pictures)).                                                                                                                                                                                                                                                                                  |
| `.backoff`        | See [Backoff](#city-pictures).                                                                                                                                                                                                                                                                                                                                                                                   |
| `.lock`           | The fetcher's lock (see [One fetcher at a time](#city-pictures)).                                                                                                                                                                                                                                                                                                                                                |
| `.tmp-<pid>-*`    | A fetch's temporary files: replies, headers and downloads, named with its process ID, since a fetch for a view can run alongside the fetcher. Each fetch deletes its own when it ends, and any older than 10 minutes when it starts (`STALE_TEMPORARY_MINUTES`), which are left over from one that was stopped.                                                                                                  |

The fetcher's log is `$alfred_workflow_cache/pictures.log`, next to `images/`: one line per city, with the item it matched, the distance and the file, or why it found nothing or failed. Each fetcher that gets the lock empties it, so it covers the last run; it and fetches for a view append to it, so their lines interleave in time order.

**Backoff.** A network failure (no connection, a timeout, Wikimedia answering 429 or 5xx, or an API error saying it's busy or failing: `ratelimited`, `readonly` or `internal_api_error_…`) isn't the city's fault, and would fail the next city too. So the fetcher stops the whole run at the first one and records a backoff for the whole cache in `images/.backoff`: its modification time (set into the future) is when to try again, and it holds the delay, which starts at 5 minutes and doubles with each failed attempt (10, 20, 40 minutes…) up to a day (`RETRY_DELAY_FIRST`, `RETRY_DELAY_MOST`). A `Retry-After` is used when it's longer. Any request that succeeds deletes the file, so the delay starts at 5 minutes again after the next failure. Being offline for a day therefore costs about nine attempts, each ending at its first request. The next run carries on from the cities still missing.

**Rate limits.** Wikimedia limits clients that send requests in quick succession, answering 429 with a `Retry-After`: in testing, after about 10 requests in a few seconds, with a `Retry-After` of 3 seconds, rising to 45 after a few runs close together. The limits are per service, so the fetcher spaces its requests to each host 2 seconds apart (`REQUEST_INTERVAL_SECONDS`), while a request to another host (Wikidata, Wikipedia, Commons, the thumbnail server) goes straight away, and waits out a 429 whose `Retry-After` is at most 60 seconds, twice at most (`RATE_LIMIT_MOST_WAIT_SECONDS`, `RATE_LIMIT_RETRIES`), before treating it as a network failure. Filling the cache for 12 test cities took 31 seconds, about 2.6 per city (three requests, one to each of Wikipedia, Commons and the thumbnail server, so none waits within a city), with no 429s; after that, only a newly added city is fetched. A city whose detail view is opened meanwhile doesn't wait its turn (see [A city's view opened before its picture](#city-pictures)).

**Starting the fetcher.** `updatePictureCache` (in `lib/pictures.js`), which `results.js` calls on every run, with Clock's whole list, once it has loaded. With the setting on, it lists `images/` once, reads the modification time of `.backoff` and of any `.failed` file, and stops if `.backoff`'s time is still in the future. Any city with no picture, no `.none`, and no `.failed` waiting for its time is missing; if any are, it starts `fetch-pictures.zsh` with `NSTask` (no shell, so city names can't be read as commands), without waiting for it, passing the missing cities as JSON with their names, countries and coordinates. The fetcher then never reads Clock's list itself, which needs Full Disk Access. Errors in all this are logged to the debugger, never shown as results. It adds nothing measurable to a run (0.11s with the setting on or off, with a full cache).

The fetcher outlives the Script Filter run that started it, and Alfred's window closing (tested in Alfred).

**A city's view opened before its picture.** The fetcher goes through the missing cities in Clock's order, so on a first fill a city's view could open more than a minute before the fetcher reaches it. So a view that opens without its picture starts a fetch for that city alone (`fetch-pictures.zsh --view`). For a detail window, `panel.zsh` starts it as the window opens, when the setting is on and the city has neither a picture nor a `.none`, with the city's record from the result's `detail_picture_city` variable (`pictureFetchRecord` in `lib/pictures.js`, the same record the fetcher gets). Nothing runs as an inline view opens, so its pulse starts it (`startViewPictureFetch` in `lib/pictures.js`) while the picture is still to come (`pictureState` says `loading`), with the record from the package's `picture-city.json`. The pulse runs every second while the picture is loading, so the package's `picture-fetch` file marks the start, and another isn't started for 30 seconds (`VIEW_FETCH_RETRY_SECONDS`). A detail window's pulse doesn't start one: it runs in the `Alfred UI` helper, which counts as running while a process it started is alive (see Scratch'n'Stick's [notes](../../wip/scratch-n-stick/dev/docs/alfred-ui.md#processes-and-launching)). The fetch runs in the background, alongside any fetcher already running, without the lock; it doesn't run while `.backoff` is waiting, and sends its three requests (four with the P18 fallback) without a pause, so the picture is there about 3 seconds after the view opens (tested in a terminal: 2.5 and 2.8 seconds, without the fetcher running). `panel.zsh` still takes 0.01s. If the fetcher reaches the same city meanwhile, both fetch it: the picture and its `.json` are each moved into place whole, so the second just replaces the first, and each fetch's temporary files are its own. The fetcher skips any city that has its picture by the time it gets there. That overlap costs four extra requests at most, which is less trouble than coordinating the two: the fetcher is JXA, which can't take a lock per city. The fetch outlives `panel.zsh` in Alfred, as it's started with `&!` (tested: with the fetcher's `.lock` held elsewhere, so only the view's fetch could run, opening a city whose picture had been deleted logged its "for its detail view" line and brought the picture back within seconds).

**Removed cities.** `updatePictureCache` also deletes the files of any city no longer in Clock's list. It's the one place that reads the whole list on every run (the fetcher only runs, and is only given cities, when a picture is missing), and listing `images/` is one directory read of a few dozen names. Two catches: it compares against the whole list, never the list narrowed by the query, and it isn't called when the list fails to load or is empty, so a lost Full Disk Access permission doesn't empty the cache.

**One fetcher at a time.** `fetch-pictures.zsh` takes a non-blocking lock when it starts and exits at once if another fetcher holds it:

```zsh
zmodload zsh/system
lock=$images/.lock
: >> $lock
zsystem flock -t 0 $lock 2>/dev/null || exit 0
```

`zsystem flock` is built into the zsh that ships with macOS. It needs the lock file to exist (`: >>` creates it, leaving it alone if it does), and it prints an error when it's refused, hence the `2>/dev/null`. The lock belongs to the process, so the kernel releases it when the fetcher exits or crashes and a stale lock can't be left behind, as it can with a PID file or a `mkdir` lock (tested: a second fetcher is refused while the first holds the lock, and gets it once the first exits). So the trigger needn't know whether a fetcher is running: starting a second one costs a zsh startup that exits straight away. The log is only opened once the lock is held, so a refused fetcher leaves the running one's log alone. A fetch for a view is the one exception to the lock (see above). If the cache is deleted (the setting turned off) and made again while a fetcher runs, the new `.lock` is a different file, which another fetcher could hold; so the fetcher checks before each city that `.lock` is still the file it locked (by inode number), and stops if not.

**Scripts.** Everything has to ship with macOS 13, the workflow's minimum (see [macOS version](#macos-version)), which rules out `jq` (macOS 15 on), and zsh can't parse JSON. So the fetcher is two scripts: `fetch-pictures.zsh` takes the lock and runs `fetch-pictures.js` as a child, so the lock is held for as long as the JXA script runs; the JXA script does everything else, running `curl`, `sips` and `mv` through `NSTask` with argument arrays, and reading the replies with `JSON.parse`. Apart from starting a fetch for a view, the zsh script exists only for the lock: JXA can't call `flock` or `open` with `O_EXLOCK` (`$.flock` and `$.open` are undefined, whichever header is imported), and Foundation's only lock, `NSDistributedLock`, is a file that can be left behind. `curl` and `sips` ship with macOS 13.

**Fetching.** `fetch-pictures.js`, one city at a time, to go easy on Wikimedia (for a view, the one city):

1. Match the city to its English Wikipedia article, by its unlocalized name (so the search matches English titles), with one request: a search (`generator=search`) with `prop=coordinates|pageimages|pageprops`, which gives each result's coordinates, page image and Wikidata item, in search order. Disambiguation pages are left out. Of the results within 50 km of Clock's coordinates (`MATCH_RADIUS_KM`), the first whose title is the city's name, alone or before a comma or bracket ("Phoenix, Arizona"), wins, otherwise the first. Search order puts the city's own article first: "New York" finds New York City, "Auckland" finds Auckland before the University of Auckland and Auckland Airport, and the distance rules out namesakes elsewhere. When no result is close enough, the name is searched for again with the city's country ("Hamilton Bermuda"), as a name shared with better-known places can fill the first 10 results (`SEARCH_LIMIT`) without the city's own: Hamilton (Bermuda), Victoria (Seychelles), Stanley (Falkland Islands), Douglas (Isle of Man) and Kingston (Norfolk Island), all in Clock's database, each matched its own article that way, 0.2–1.3 km away. Some articles have no coordinates in the API ("Benicia, California"), which would leave a namesake nearby (Benicia Refinery) as the match, so when no result close enough is titled with the city's name, the coordinates of those titled with it that have none are taken from their Wikidata items, with one more request (`closeByWikidata`). Matching through Wikidata's search (`wbsearchentities`) also worked, but took three requests to Wikidata (the search, the results' coordinates, the item's sitelink to its article), 2 seconds apart.
2. Take the article's page image, which the API limits to free images. If there's none, it isn't a single photograph (an SVG, or a file named as a flag, coat of arms, emblem, seal, logo, map, montage or collage: `isPhotograph`; a montage is too busy cropped to the slot), or it isn't on Commons, take the P18 image of the article's Wikidata item, with one more request (Wikidata's own page image is its P18). The log line names a page image that was passed over.
3. Get the file's thumbnail URL from Commons at 960px (`iiurlwidth`), with its artist and licence.
4. Download it to a temporary file, convert it with `sips` to a JPEG (quality 80; resampled only if wider than 960px, which also shrinks the large PNGs), write `<slug>.json`, and `mv` the picture into place. If there's no picture, write `<slug>.none`; if the fetch fails for this city alone, `<slug>.failed`. On a network failure, write `.backoff` and stop.

Requests carry a User-Agent naming the workflow, its version and a URL to get in touch through, as Wikimedia's API policy asks (`USER_AGENT`): the GitHub repo, where issues can be opened. The version is read from `info.plist` when Alfred's variable isn't there, as in a fetch started by the inline view's pulse.

**Showing it.** The detail view has a slot for the picture, 210×140pt (`PICTURE_SIZE` in `lib/panel.js`), with the picture cropped to fill it (`resize: fill`). The pulse checks the cache on every run, every second while the picture is loading (`pictureState` in `lib/pictures.js`) and sets the slot's image view to the picture's path in its `update`, or shows the "Loading…" placeholder stacked under it while the picture can still arrive: there's no `.none`, and neither `.backoff` nor the city's `.failed` is waiting. That's a few stats in a process that runs anyway, and a view shows its picture within a second of it arriving (tested: about 4 seconds after opening a city with none, with the fetch for its view). Telling open views directly would need a way to find and message each `Alfred UI` process, for no visible gain. Now Playing's pulse sets its artwork's image view to a file path in every update, so sending the same path on every run is a known pattern; its notes also found that an image arriving by update can keep a smaller placeholder's size, so the slot has a fixed size. When the view opens with no picture to come (the setting off, a `.none`, or a fetch waiting out a failure), it has no slot at all, and the city's name and time sit at the left (see [The layout](#the-layout)). If the picture turns out to be unavailable while the view is open, or the setting is turned off, the slot goes blank until the view is next opened.

**Crediting it.** Most pictures are CC BY or CC BY-SA. Showing them privately on the user's own Mac isn't sharing them, which is what triggers the licences' attribution requirement, but Wikimedia asks reusers to credit a picture beside it, and a screenshot of the view that's shared would need the credit. So the credit is there without taking space: a tooltip over the picture, e.g. "Photo by Gerd Eichmann, CC BY-SA 4.0" and "Click to open on Wikimedia Commons" (`formatPictureCredit` in `lib/format.js`, from the city's `<slug>.json`), and clicking the picture opens the Commons file's page, which credits it in full. A custom picture's tooltip names its host ("Image from example.com") or its file, and clicking opens the URL or shows the file in Finder (`pictureClick` in `lib/pictures.js`). The click can't go to the image view, as a `clicked` event on one never fires (as [Now Playing found](../../release/now-playing/DEVELOPMENT.md)), so it goes to `picturelink`, a borderless button with no text or image stacked over the picture, as Now Playing's `opendefault` is. The pulse shows it with the picture, setting its `tooltip` and accessibility label in each `update`, and hides it otherwise. Its `actioned` event runs `detail.js open-picture`, which opens the link, or selects the file in a Finder window, with `NSWorkspace`. The button covers the picture, so the window can't be dragged by the picture. There's no pointing-hand cursor to show it's clickable (see [Alfred requests](../../Alfred%20requests.md)).

**To check:**

- `PICTURE_WIDTH`: 960px is more than twice the slot's width (420px at 2x), with room for cropping; a smaller width would save space in the cache.
- That `zsystem flock -t 0` refuses at once, without waiting, on macOS 13's zsh 5.8.1. Tested only on zsh 5.9.

### Behaviour

`results.js` reads the cities (see [Reading it](#reading-it)), keeps them in Clock's order unless they're sorted by time zone (see [Configuration](#configuration)), and filters them in the script: every word typed must start a word of the city's name or country, ignoring case and accents. Alfred's own filtering is off, because it would hide every city when a time is typed. Each item's `uid` is Clock's `identifier` for the city: on a rerun, Alfred keeps the selection on the item with the selected item's `uid`, where without one it jumps back to the first item. `skipknowledge: true` in the output stops Alfred reordering the items by usage, which `uid`s would otherwise allow, so they stay in Clock's order.

An error anywhere in the run gives a single result, "World Clock Cities hit an error", with its message as the subtitle, and the stack to the debugger (`run` in `results.js`): a Script Filter that throws gives Alfred no output, so it would show nothing at all. Errors aren't caught city by city, as a city that can't be described (a zone `NSTimeZone` rejects) would also break finding the local city, anchoring a typed time and sorting, and Clock's zones come from the same macOS time zone data, so it shouldn't happen.

Every result defines ⌘, ⌥ and ⌃ modifiers (`withInertMods` in `results.js`); those without an action of their own are inert (`valid: false`, with the result's own subtitle). Without them Alfred applies its own modifiers, ⌥ "Search in Finder" and ⌃ "Search with default fallback", which the `strictmods` flag in the JSON doesn't stop. ⇧ is left alone for Quick Look, which shows the city's picture when it has one (`quicklookurl`, from `picturePaths` in `lib/pictures.js`). On an item with no `quicklookurl` and no file `type`, Alfred's ⇧ does nothing, even when its `arg` is a path.

#### Action keys

Each of a city result's actions has a User Configuration popup that sets its key: no modifier (↩ alone), ⌘, ⌥ or ⌃. They're defined in `CITY_ACTIONS` in `results.js`, with their defaults:

| Variable            | Action                             | Default     | Keys      |
| ------------------- | ---------------------------------- | ----------- | --------- |
| `key_detail`        | Show detail view (the inline view) | no modifier | any       |
| `key_detail_window` | Open detail window                 | ⌘           | any       |
| `key_edit_cities`   | Edit cities in Clock app           | ⌥           | any       |
| `key_other_details` | Show alternative result detail     | ⌃           | ⌘, ⌥ or ⌃ |

The last isn't an action but the subtitle shown while its modifier is held (`valid: false`), so it can't be ↩ alone. ⇧ is left out, as it's Alfred's Quick Look key, and so is fn, which some keyboards don't have and which turns ↩ into the keypad's Enter on some Macs. Alfred's JSON takes modifier combinations too (`"cmd+alt"`), but each one offered needs its own connection (see below), and four actions fit four keys.

`cityActionKeys` gives out the keys in the table's order, so when two actions are set to the same key, the earlier one has it and the later one has none, and a result above the cities says so (`keyClashItem`): "Two actions are set to ⌘", "“Show detail view” has it, so “Open detail window” is off". An unset or unknown value counts as the default. With no action on ↩ alone, the city result is `valid: false`, so ↩ does nothing rather than closing Alfred; its modifiers still work.

Alfred's connections have fixed modifiers, set in the workflow editor, so the keys can't choose the connection. Instead the Script Filter has four connections, ↩ alone, ⌘, ⌥ and ⌃, all to one Conditional utility, and each key's variables name its action as `city_action` (`detail`, `window` or `clock`). The Conditional routes on it, to the inline view's Alfred UI object, or through a Hide Alfred utility to the detail window's Run Script or to `open-clock.applescript`; its else branch is hidden and goes nowhere. ↩ alone has a fifth connection, straight to the inline view's object, and when the inline view is its action it has no `city_action`, so that only the direct connection opens it (see [Keys](#keys)). A modifier's variables replace the item's, so each key's repeat the city's (`clockCityItem`).

The Script Filter runs 0.2s after typing pauses (Run Behaviour › Custom delay; in `info.plist`, `queuedelaymode` 2 and `queuedelaycustom` 2, in tenths of a second), and immediately for the first character. That skips most partly typed times without slowing down filtering, which "Automatic after last character typed" (`queuedelaymode` 1) did.

Each result is laid out as in [Clock mode](#clock-mode), and the output asks Alfred to rerun the script on the minute (see `rerun` in [More details](#more-details)). While the workflow's debugger is open (`alfred_debug` is 1), the computed values for the listed cities are also written to stderr as one JSON array (`logCityInfos`), and a typed time as what it was read as (`logTypedTime`).

A query starting with a digit, `+`, `-` or `−` is a time (see [Time input](#time-input)). One that gives a moment lists the cities at that moment, laid out as in [Meeting mode](#meeting-mode), or as in [Clock mode](#clock-mode) with the mode switch (see [Switching modes](#switching-modes)), and in the same order as now, including with an anchor city (`9am London` doesn't move London to the top); the text after a relative time narrows the list. One that doesn't give a moment shows a single message. What the query was read as goes to stderr first, on one line starting "Typed time:" (`logTypedTime`), with the moment also shown in the zone it was read in. Only now and relative times rerun: a clock time is a fixed moment, while a relative time moves with the clock.

When the list can't be loaded, the script returns a single explanatory result: the file is missing, the file exists but can't be read (no Full Disk Access), or Clock's list is empty.

#### macOS version

The workflow needs macOS 13 Ventura or later, the first macOS with the Clock app (macOS 11 and 12 have a World Clock widget but no app or city list behind it). Alfred 6 runs on macOS 12, so `results.js` checks first: on an older macOS (`macOSMajorVersion` below `MINIMUM_MACOS`) it returns a single result saying so, before loading `lib/`, so none of the rest runs. Without it, macOS 12 would get the "Can't find Clock's city list" result, which tells the user to open an app they don't have. Every other entry point (the inline view, the detail window, opening Clock) is reached through a city result, so the Script Filter is the only place it's needed. `NSProcessInfo`'s `operatingSystemVersion` comes through JXA as an object of strings (`{ majorVersion: "13", … }`), hence the `Number`. Tested by running the script with `MINIMUM_MACOS` raised above the running version; not yet tested on a real macOS 12.

### Testing

Run `results.js` from the workflow folder, with the query as its argument. In Alfred it reads Clock's real city list, but outside Alfred that usually fails: a terminal or Claude Code session normally lacks Full Disk Access (see [Access](#access)). So when the environment variable `WCC_CITIES_PLIST` is set, the script reads the file it names instead. Alfred only sets it when it's given a value in the workflow's variables (see below). That file is read directly, not through cfprefsd, which caches a file once it has read it and would miss later edits to it.

`test/cities.plist` is a city list for testing, in the same format as Clock's:

```zsh
WCC_CITIES_PLIST=test/cities.plist ./results.js "new"
WCC_CITIES_PLIST=/nonexistent ./results.js          # the "can't find" result
WCC_NOW=x WCC_CITIES_PLIST=test/cities.plist ./results.js   # the error result
```

User Configuration values come from the environment, as Alfred passes them, e.g. `time_format=24 WCC_CITIES_PLIST=test/cities.plist ./results.js`. Add `alfred_debug=1` for the logs the debugger shows (see [Behaviour](#behaviour)).

To pretend it's another time, set `WCC_NOW` to an ISO 8601 date and time, e.g. to try a time just before New Zealand's clocks go forward:

```zsh
WCC_TZ=Pacific/Auckland WCC_NOW=2026-09-26T12:00+12:00 WCC_CITIES_PLIST=test/cities.plist ./results.js "9am mon"
```

To try another home city, set `WCC_TZ` to an IANA zone name: the workflow takes it as the Mac's zone (`macTimeZone`), so the city in that zone becomes the local one (`home_city` names one, as the setting does). In a terminal:

```zsh
WCC_TZ=America/New_York WCC_CITIES_PLIST=test/cities.plist ./results.js
```

It's `WCC_TZ` rather than the system's `TZ` because Alfred passes every workflow variable to every script, a "Don't Export" one with its value blanked, published copies included. An empty `TZ` isn't the same as an unset one: JavaScript's own `Date` and the Unix tools take it as UTC, though Foundation ignores it. `WCC_TZ` changes only the zone the workflow treats as the Mac's; JavaScript's local time stays the real one, so give `WCC_NOW` an offset.

In Alfred, set any of these as workflow environment variables (the [𝒙] sheet), with Don't Export ticked. A relative `WCC_CITIES_PLIST` is relative to the workflow folder, so `test/cities.plist` works. They're saved in `info.plist`, but the pre-commit hook blocks a commit while a Don't Export variable has a value, so they can't be committed by mistake. An empty `WCC_CITIES_PLIST`, `WCC_NOW` or `WCC_TZ` counts as unset (`environmentValue` in `lib/cities.js`), so they can be left in the sheet, empty, between tests. The detail views follow `WCC_NOW` and `WCC_TZ` too, though their pulse runs in Alfred's UI helper, which doesn't get the workflow's variables: `results.js` saves them in `panels/shown-time.json` with the time its results show, and the pulse uses them from there (see `saveShownTime` in `lib/detail.js`). So the views pick up a change to them, or their removal, the next time the keyword is used.

To try the detail view's scripts, build a city's detail window package in a scratch cache from the ⌘ modifier's variables (with a time as the query for meeting mode), then run its pulse (from anywhere, since `detail.js` finds `lib/` itself). `results.js` builds the inline packages in the cache it's given, and a result's arg is its package:

```zsh
item=$(WCC_CITIES_PLIST=test/cities.plist ./results.js 2>/dev/null | jq '.items[0].mods.cmd.variables')
for key in detail_slug detail_city detail_picture detail_clock_change detail_launch; do export $key="$(jq -r .$key <<< $item)"; done
package=$(alfred_workflow_cache=/tmp/wcc-test ./panel.zsh)
$package/detail.js
./detail.js ui 1 0 0 24 30    # a detail window's layout variant: picture slot, clock change line, window buttons, corner radius, transparency
inline=$(WCC_CITIES_PLIST=test/cities.plist alfred_workflow_cache=/tmp/wcc-test ./results.js 2>/dev/null | jq -r '.items[0].arg')
$inline/detail.js             # an inline view's pulse
```

`panel.zsh` takes the window preferences from the environment, as Alfred passes them: `window_buttons=0 corner_radius=24 transparency=30 ./panel.zsh`.

To see a detail window without Alfred, open the package with Alfred's UI helper, which runs its pulse as Alfred would, then take a screenshot of its window (`screencapture -l <window number>`, the number from `CGWindowListCopyWindowInfo`). Each `open -n` starts another helper; quit them with `pkill -f "Alfred UI.app.*wcc-test"`. Test windows save their position and size in `com.runningwithcrayons.Alfred-UI`'s defaults, as `NSWindow Frame <package name>-<hash>`; delete those keys afterwards.

```zsh
open -n "/Applications/Alfred 6.app/Contents/Alfred UI/Alfred UI.app" --args $package
```

The Alfred JSON goes to stdout, so `2>/dev/null` shows just the JSON. osascript also echoes it to stderr, after the computed values when `alfred_debug` is 1.

To try the picture cache, point the cache at a scratch folder. `results.js` starts the fetcher in the background for any city missing a picture, as in Alfred; `fetch-pictures.zsh` can also be run directly, with cities as JSON, and waits until it's done:

```zsh
export alfred_workflow_cache=/tmp/wcc-test WCC_CITIES_PLIST=test/cities.plist
./results.js > /dev/null                 # starts the fetcher if a picture is missing
cat /tmp/wcc-test/override/pictures.log; ls /tmp/wcc-test/override/images
./fetch-pictures.zsh '[{"slug":"999","name":"Paris","latitude":48.86,"longitude":2.35}]'
download_thumbnails=0 ./results.js > /dev/null   # deletes the cache and the log
https_proxy=http://127.0.0.1:9 ./results.js      # curl fails, as when offline: sets .backoff
```

A city that isn't in the list (like slug 999 above) is deleted from the cache by the next run of `results.js`. To end a backoff early, delete `images/.backoff`.

`test/` and `resources/` are in `.wfignore`, so they aren't shipped.

#### The cache for another city list

While `WCC_CITIES_PLIST` is set, the workflow keeps its cache (pictures, the fetcher's log and the detail view packages) in `override/` inside its cache folder, so the real list's cache is left alone. Otherwise switching lists would cost the real cities their pictures and packages, since each run deletes those of cities not in the list it read, and switching back would fetch every picture again. `workflowCacheDir` in `lib/pictures.js`, `panel.zsh` and `fetch-pictures.zsh` each apply the rule, as each is started with Alfred's variables. The exception is the fetch an inline view's pulse starts, which is given the folder its package is in: it's started with `WCC_CITIES_PLIST` empty, so the rule isn't applied twice.

#### Screenshots

The user guide's screenshots use `test/demo-cities.plist`, a list of familiar cities (Auckland, Sydney, Tokyo, Paris, London, New York, San Francisco), rather than anyone's own list. To take them, set `WCC_CITIES_PLIST` to `test/demo-cities.plist` in the [𝒙] sheet, with `WCC_NOW` and `WCC_TZ` for a particular moment or home city, and empty it afterwards. Its entries come from Clock's database as the test list's do (see [The test city list](#the-test-city-list)); Auckland, London and New York are the test list's.

#### The test city list

Its entries come from the database Clock picks cities from, `/System/Library/PrivateFrameworks/AppSupport.framework/Versions/A/Resources/CityInfo.db` (SQLite; tables `cities` and `locales`), so the identifiers, coordinates and time zones are real. A city's `countryName` is its `country_override` if it has one, otherwise its locale's `country_name`; that matches every entry in the stale copy. `displayNameIncludingCountryUsesOnlyCountry` is set where the city and country names are the same, which is a guess at Clock's rule. Clock's live list doesn't always use the database's country names, and where it differs the test list follows Clock: London's `countryName` and `unlocalizedCountryName` are "Great Britain", where the database has "England", and US cities' `countryName` is "USA", with `unlocalizedCountryName` the database's "U.S.A.".

The cities are chosen for edge cases:

| City                   | Edge case                                                                                         |
| ---------------------- | ------------------------------------------------------------------------------------------------- |
| Auckland, Wellington   | Southern hemisphere daylight saving; two cities in the same zone (local city tiebreak)            |
| Kolkata                | Half-hour offset (+5:30)                                                                          |
| Kathmandu              | 45-minute offset (+5:45); zone stored as the old alias `Asia/Katmandu`                            |
| Singapore              | City-state: city and country names are the same; Hong Kong's time, but not its zone (local city)  |
| Hong Kong              | Country override "Hong Kong SAR, China", but locale code `CN` (so its flag would be China's)      |
| London                 | Country override "England" in the database, "Great Britain" in Clock's list; UTC+0 in winter      |
| Vatican City           | No locale code or country name in the database: no flag, no country                               |
| Longyearbyen           | 78°N: midnight sun and polar night                                                                |
| New York               | Northern hemisphere daylight saving                                                               |
| Phoenix                | No daylight saving, unlike the rest of its region; same country as New York                       |
| Amundsen–Scott Station | The South Pole, −90° exactly; zone `Antarctica/South_Pole` (an alias, following New Zealand time) |

## No public API

The Clock app (`/System/Applications/Clock.app`, bundle ID `com.apple.clock`) has no supported way for another app to read its World Clock cities:

- No AppleScript dictionary (no `.sdef`, no `OSAScriptingDefinition`; `sdef /System/Applications/Clock.app` fails with error -192), so AppleScript only has the generic `activate`/`quit` and UI scripting through System Events.
- No Automator actions (nothing for Clock in `/System/Library/Automator`).
- The App Intents it declares in `NSUserActivityTypes` are all for alarms (`MTCreateAlarmIntent`, `MTGetAlarmsIntent`, …). The only other App Intent is `OpenTabIntent` in the World Clock widget extension ("Open Clock Tab" in Shortcuts), which opens a tab and returns nothing.
- `Info.plist` has no `CFBundleURLTypes`; its URL schemes are under `PrivateURLSchemes` (see [Opening Clock](#opening-clock)).

## Where the cities are stored

From macOS 15 the list is in the Clock app's sandbox container:

```
~/Library/Containers/com.apple.clock/Data/Library/Preferences/com.apple.mobiletimer.plist
```

On macOS 13 and 14, Clock isn't sandboxed and keeps it in the user's own preferences, `~/Library/Preferences/com.apple.mobiletimer.plist`, which isn't protected (see [Access](#access)). The container on this Mac was created on 18 September 2024, two days after macOS 15.0 shipped, and the copy in `~/Library/Preferences` was last written by macOS 14.5, so the move came with macOS 15. A Mac upgraded from 14 keeps the old copy (see below), so `citiesSource` (in `lib/cities.js`) reads the container's file when it exists and the one in `~/Library/Preferences` only when it doesn't. Checking that a file exists doesn't need Full Disk Access, so a Mac on macOS 15 or later without it gets the "can't read" result rather than the old copy. Confirmed on macOS 13: the workflow reads the list from `~/Library/Preferences`. There, the first run showed the cities' times with no names; after a city was added in Clock, they had them. That looks like entries without a localized `name` until Clock rewrote the list, so `withNames` fills `name` and `countryName` from `unlocalizedName` and `unlocalizedCountryName` when they're missing. The entries weren't seen before the rewrite, so that's a likely explanation, not a confirmed one.

It's under the key `cities`. Each entry looks like this (from an older copy of the same domain; the live file has the same shape):

```
{
  city = {
    name = Wellington;              // localized
    unlocalizedName = Wellington;
    countryName = "New Zealand";
    unlocalizedCountryName = "New Zealand";
    timeZone = "Pacific/Auckland";  // IANA name
    latitude = "-41.28333";
    longitude = "174.7833";
    localeCode = NZ;
    identifier = 316;
    yahooCode = "NZXX0049|2351310";
    displayNameIncludingCountryUsesOnlyCountry = 0;
  };
  languageCode = en;
  type = 2;
}
```

The array is in the order the cities appear in Clock. Checked on macOS 27.2 against a Clock app showing Auckland, Canberra, Los Angeles, New York and London: the container file lists exactly those, in that order, and had been modified that day.

The file isn't always current. Adding or removing a city writes it straight away, but reordering doesn't (checked on macOS 27.2 by watching the file's modification time): the new order reaches cfprefsd, the service that holds apps' preferences and writes them to their files, when Clock quits, and the file only when Clock next launches. While Clock is open after a reorder, neither has it, and if Clock is force quit, the new order is lost. So the workflow reads the list through cfprefsd (see [Reading it](#reading-it)), which shows a reorder once Clock has quit; nothing shows it sooner.

Things that look like the answer but aren't:

- On macOS 15 and later, `~/Library/Preferences/com.apple.mobiletimer.plist`, which is what `defaults read com.apple.mobiletimer` and `NSUserDefaults` (suite `com.apple.mobiletimer`) read. On a Mac upgraded from macOS 14 it holds the list as it was before the upgrade (here, `citiesLastModified` 2024-07-15 and `LatestUpdateVersion` "Version 14.5"), and Clock doesn't update it.
- `~/Library/Group Containers/group.com.apple.mobiletimerd/` holds Core Data stores (`local.sqlite`, `analytics.sqlite`). The alarms moved there (`MTAlarmStorageMigratedToCoreData = 1` in `com.apple.mobiletimerd` preferences); the cities aren't needed from it.

### Access

Both containers (macOS 15 and later) are covered by macOS app data protection: reading them fails with "Operation not permitted" unless the reading process has Full Disk Access. Alfred asks for Full Disk Access on first launch, so scripts run by Alfred can normally read the file. A process without it (including a terminal or Claude Code session that hasn't been granted it) can't, which matters when testing scripts outside Alfred.

On macOS 13 and 14 the list is in `~/Library/Preferences`, which any process can read, so Full Disk Access isn't needed there.

The workflow should still handle the file being unreadable or missing (Full Disk Access not granted, or a future macOS moving it) with a single explanatory result rather than an empty list or a script error.

### Reading it

Read it through cfprefsd with the file's full path, without `.plist`, as the domain. On macOS 13 and 14 that's the path in `~/Library/Preferences`, which cfprefsd reads the same way (checked against the old copy here). Not by the domain name `com.apple.mobiletimer` (`NSUserDefaults` suite, or `defaults read com.apple.mobiletimer`), which gets the stale copy in `~/Library/Preferences`. In JXA:

```js
ObjC.import("Foundation");
ObjC.import("CoreFoundation");
const domain = $("~/Library/Containers/com.apple.clock/Data/Library/Preferences/com.apple.mobiletimer").stringByExpandingTildeInPath;
const ref = $.CFPreferencesCopyAppValue($("cities"), domain);
const cities = (ref && ObjC.deepUnwrap(ObjC.castRefToObject(ref))) || []; // empty if unreadable
cities.map(c => c.city.name + ": " + new Intl.DateTimeFormat("en-NZ", {
  timeZone: c.city.timeZone, weekday: "short", hour: "numeric", minute: "2-digit"
}).format(new Date()));
```

Without Full Disk Access, cfprefsd returns nothing, the same as when there's no list. To tell those apart, `loadCities` (in `lib/cities.js`) also reads the file directly with `NSDictionary.dictionaryWithContentsOfFile`, which fails without access, and falls back to the file's list if cfprefsd has none.

From a terminal with Full Disk Access, for a quick look (the first through cfprefsd, the second from the file):

```zsh
defaults read ~/Library/Containers/com.apple.clock/Data/Library/Preferences/com.apple.mobiletimer.plist cities | grep unlocalizedName
plutil -extract cities json -o - ~/Library/Containers/com.apple.clock/Data/Library/Preferences/com.apple.mobiletimer.plist |
  jq -r '.[].city | "\(.unlocalizedName)\t\(.timeZone)"'
```

JXA and Foundation ship with macOS, so the workflow needs no dependencies (unlike `jq`, which only ships from macOS 15).

## Opening Clock

Clock reopens on the last-used tab (`LAST_SELECTED_VIEW` in Clock's preferences). ⌥↩ runs `open-clock.applescript`, which gets to the World Clock tab through Clock's View menu:

1. `reopen` and `activate` Clock. It's addressed by its bundle ID (`com.apple.clock`), here and in System Events, as its name is localized ("Uhr" in German, "Horloge" in French). `reopen` gives a running Clock a window, as clicking its Dock icon does. Closing Clock's last window quits it (⌘W did, in testing), so "running with no window" rarely happens anyway.
2. Through System Events, wait up to 5 seconds for Clock's window, since the menus aren't set up before it on launch.
3. Find the menu item whose key is ⌘ alone with `1` (`AXMenuItemCmdChar` "1", `AXMenuItemCmdModifiers` 0), looking through every menu but the Apple menu, and perform its `AXPress` action. On macOS 27.2 that's View › World Clock; Alarms, Stopwatch and Timers are ⌘2 to ⌘4. The key doesn't depend on the language, unlike the item's name, and doesn't depend on Clock's menus staying in the same order, unlike a position.

Tested from a terminal on macOS 27.2, checking which View menu item had the tick (`AXMenuItemMarkChar`) after each run: with Clock running on another tab, in front or behind another app (0.5–0.8s, Clock coming to the front); and with Clock quit on another tab (1s).

What didn't work, or works less well:

- `AXPress` through JXA (`….menuItems[0].actions.byName("AXPress").perform()`, or `.click()` on the item) silently did nothing, while the same press from AppleScript worked. Hence the one AppleScript file in a JXA workflow.
- A ⌘1 keystroke works, but goes to whichever app is in front, so if the focus moves at the wrong moment it lands in the wrong app. `AXPress` goes to Clock whether it's in front or not.

It needs Accessibility access for Alfred, which Alfred also asks for on first launch (for pasting, among others), and Automation access to System Events, which macOS asks for the first time it runs. Without either, or if Clock has no item on ⌘1, Clock still opens, on its last tab, and the script logs why to the debugger. The menu could change in any macOS update; the fallback is the same.

Tested from Alfred on macOS 27.2.1: the script runs with Alfred's permissions, not the terminal's. With both turned off (Alfred 6 under Privacy & Security › Device Control and Data Access, the pane macOS 27 calls Accessibility, and System Events under Alfred 6 in Privacy & Security › Automation), ⌥↩ opened Clock on its last tab, and the debugger logged "Couldn't switch Clock to World Clock" with the error. The user sees nothing else, as Alfred closes when the action runs. That's left as it is: Alfred asks for the first permission when it first launches, so few users will be without it. The first-run Automation prompt wasn't seen, since Alfred already had the permission; `tccutil reset AppleEvents com.runningwithcrayons.Alfred` would bring it back, along with Alfred's prompts for every other app it controls.

Other ways to land on the World Clock tab, not used:

- **Shortcuts "Open Clock Tab"** (`OpenTabIntent`), with Destination World Clock. Works. Its `ClockDestination` enum has the cases `worldclock`, `alarm`, `timer` and `stopwatch`. The system delivers the intent to Clock itself, which logs `didSelectTab MTTab(rawValue: 0) with delegate … MTAppIntentsProvider` and then `-[MTAAppController appIntentsProvider:didSelectTab:]: Handling AppIntents action for MTProviderTabClock`. There's no public API for one app to perform another app's App Intent (Shortcuts does it through private system services), so a workflow has to go through a shortcut: ship a one-action `.shortcut` file for the user to import, then run it with `shortcuts run "<name>"`. That means an install step: the file has to be signed to import (`shortcuts sign`), opening it only shows Shortcuts' import sheet, which the user can cancel, and the shortcut can end up with another name. Alfred has no install hook to offer it from, so it would have to be offered on first use or behind a setting. It's the fallback if the menu stops working.
- **URL schemes don't work.** Clock's `Info.plist` lists `clock-worldclock`, `clock-alarm`, `clock-stopwatch`, `clock-sleep-alarm`, `clock-timer` and `clock-timer-running` under `PrivateURLSchemes`, and Launch Services maps them to Clock (`lsregister -dump` lists them as claimed schemes). Clock receives them (its log shows `MTASceneManager … openURLContexts:` with the URL) but does nothing more: on macOS 27.2, `clock-worldclock://`, `clock-worldclock:`, `clock-worldclock:/`, `clock-worldclock://worldclock`, `clock-worldclock://open`, `clock-stopwatch://`, `clock-timer://` and `clock-alarm://` were each followed by no `didSelectTab` or other Clock log line (and where the window was watched, the tab didn't change). The schemes are undocumented, and the Mac app appears to accept and ignore them.
- Setting `LAST_SELECTED_VIEW` in the container's `com.apple.clock.plist` before launching Clock. Writing another app's preferences is fragile (`cfprefsd` caches them while Clock runs) and risks corrupting its settings; avoid.

To check what Clock does with an input, watch its own log while trying it:

```zsh
/usr/bin/log stream --style compact --predicate 'process == "Clock" AND subsystem == "com.apple.mobiletimer.logging"'
```

(Use `/usr/bin/log`: in zsh, `log` is a shell builtin.)

Switching tabs through the menu logs little, and nothing at all for World Clock, so to see which tab Clock is on, read the ticks in its View menu (needs Accessibility access for the terminal); the ticked item shows `✓`:

```zsh
osascript -e 'tell application "System Events" to tell process "Clock" to get {name, value of attribute "AXMenuItemMarkChar"} of menu items 1 thru 4 of menu 1 of menu bar item "View" of menu bar 1'
```

## Ideas

An initial brainstorm of what the workflow should do. Decisions so far are in [Design](#design); the rest is undecided.

### Core behaviour

- Triggered by a keyword, the workflow reads the cities from Clock's list (see [Where the cities are stored](#where-the-cities-are-stored)): city, country, coordinates and time zone. The offset isn't stored but follows from the IANA time zone, daylight saving included.
- For each city, show the current local time, using the current time and the Mac's own time zone as the reference.
- Show the daylight situation in each city, ideally without an online API: how long since or until sunrise or sunset, reflected in both the result's icon and its subtitle. Sunrise and sunset can be calculated from the coordinates and date, so this should be possible offline. States could include day, golden hour, twilight and night, and polar regions can have 24-hour daylight or darkness with no sunrise or sunset to count down to.
- ↩ copies the city's info to the clipboard.
- ⌥↩ opens Clock on the World Clock tab for editing the list (see [Opening Clock](#opening-clock) for how).
- Read-only: adding, removing and reordering cities stays in Clock.
- Possibly an optional city list in the workflow's own configuration, for when Clock's list can't be read.

### Feature ideas

- **Live times:** times and countdowns keep updating while Alfred is open.
- **Time conversion:** e.g. `wcc 3pm` shows what 3pm local time is in every city, and `wcc 9am London` converts from a city's time. Useful for planning calls.
- **Working hours:** mark cities where it's outside working hours or the middle of the night (e.g. "Asleep · 2:14 AM"). Combined with conversion, find an hour that suits everyone. Working hours could be a setting.
- **Day labels:** "Tomorrow" or "Yesterday" when a city's date differs from local.
- **Upcoming clock changes:** e.g. "Clocks go back Sunday (−1h)" when a city's daylight saving change is close.
- **Country flags**, from the country code (e.g. `NZ` → 🇳🇿).
- **More copy options:** copy just the time, or all cities as a list for pasting into a message; Large Type for showing the time across a room.
- **Cities not in Clock:** e.g. `wcc tokyo` matches any time zone macOS knows when the city isn't in the list. Without coordinates these would show the time only, no daylight info.
- **Local city:** if one of the cities is in the Mac's time zone, mark it as local and use it as the reference in subtitles (e.g. "+11h from you").
- **Small extras:** day length and how it's changing (e.g. "10h 12m, +2m/day").
- **Public holidays** in the working status. macOS has no holiday data: CLDR, where the weekends come from, has none, and neither does Foundation or `Intl`. Calendar's holiday calendars are subscriptions served by Apple. A user's subscribed holiday calendars could be read through EventKit, but that needs Calendar access for Alfred and only covers the countries they've added. Otherwise it would need an online source (public holiday feeds, or a keyless API such as Nager.Date), cached a year at a time in `$alfred_workflow_cache`; regional holidays (US and Australian states, New Zealand's anniversary days) are patchy everywhere. The most promising option is offline: [date-holidays](https://www.npmjs.com/package/date-holidays), a maintained JavaScript library with rules for countries worldwide and their regions, which could be vendored. Its code is ISC-licensed but its data is CC-BY-SA-4.0, so shipping it means crediting it, with share-alike terms on the data. It's large (the npm package unpacks to 12 MB, including dependencies such as moment-timezone), so it would load only in meeting mode, caching each country's holidays a year at a time. Clock gives a city's country but not its region, so national holidays come free and regional ones would need a per-city setting. TO-DO, if pursued: check that its browser bundle runs under JXA, and how long it takes to load.
- Weather is out of scope: it would need an online service and an API key. So is moon phase: it's the same everywhere at a given moment, so it isn't a property of a city, and would suit a separate workflow.

## Caveats

The file location and format are undocumented and private to Apple. They have already changed once (the move into the sandbox container in macOS 15 left the old copy behind; the workflow reads either, see [Where the cities are stored](#where-the-cities-are-stored)), and could change again in any macOS update without notice.
