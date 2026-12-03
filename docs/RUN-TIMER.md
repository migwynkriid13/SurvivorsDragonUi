# Run timer and boss countdown

In Onyxia's Lair, a boss skull at the right end of the pill marks 5:00. The
pill shows the run time during the whelp phase. **BOSS IN** appears when the
Regular **Boss countdown** option is on. At 5:00,
Onyxia wakes on Normal through Heroic IX or Emberstrife enters on Oblivion.
The pill fills, the skull gains a red pulse, and the fill uses the Endless
glitter effect while elapsed time keeps counting. Performance Mode keeps the
full pill and skull static. The pill and detached captions layer beneath
upgrade cards like the regular timer. Timing follows the native clock through
pauses and choices.

The installed client identifies the raid as `onyxia` in the zone feed. Its
native raid HUD writes `preludeLen` as 300 seconds. The addon applies that
range to `AZS_GetRunTime()` after the current zone and run arrive. The 5:00
boundary only controls the display. The client owns boss arrivals, raid
notices and revive information. The Lair uses the Regular timer options.

In `/sdui` → **Encounters** → **Run timer**, **Text below the bar** flips both
timer captions below the bar. Turn it off to keep them above. **Detach timer text**
gives the run time and boss countdown their own **Run timer text (detached)**
Layout handle, allowing both to move and scale together anywhere on screen.
Both options default off and preview immediately; Confirm saves, Cancel
restores, profiles retain the choices and full resets restore attached text above.

Reattaching keeps the detached position for later use. The above/below control
applies while attached and dims while detached. Detached text has independent
Layout visibility and can remain visible with the timer bar hidden. It still
requires a valid active native clock and the enabled custom timer. Retiring the
native clock clears its captions rather than preserving old gameplay values.

The reusable caption seat moves between the original bar overlay and a separate
Layout owner. The existing clock/countdown reader, fonts, segment rendering and
pause-aware native values are shared. Text bounds and the affix lane follow the
selected placement. No new timer getter, event, updater, artwork or SavedVariable
is added. Packaged-client input and appearance remain unverified.

`/sdui` → **Run timer** starts with **Enable custom run timer**, on by default.
Turn it off to use the game's original timer and next-boss line again. The
matching game option is turned back on too. **Boss bars** has an independent
**Enable custom boss bars** switch, also on by default; turning it off restores
the game's boss and guardian health bars.

**Boss bars** also has **Show current health** and **Show maximum health**, both
on by default. Together they show `current / maximum`; either value alone has no
slash, and turning both off hides the health text while keeping the fill when
percentages are off. These
choices apply to every row in this view, including enabled guardian rows. The
Guardian tracker has its own independent pair.

The normalized `bossShowCurrentHealth` / `bossShowMaximumHealth` booleans use the
existing display table and shared preview, Confirm, Cancel/discard, profiles and
both full resets. Missing or invalid values and resets use true. The shared
encounter formatter defaults to compact K/M/B/T numbers, caches only each label's
current effective values and checks actual text/visibility before writing.

**Shorten health numbers** in `/sdui` → **Encounters** → **Boss bars** defaults on.
Off uses full whole-number health, with no K/M/B/T suffixes or exponent notation.
The independent `bossShortHealth` boolean shares the existing display draft,
Confirm/Cancel/discard, profiles and both resets; missing/invalid values and
resets use true. It includes guardian rows enabled in this boss view. Current/
maximum visibility and native fill/data stay unchanged. The shared formatter's
cache includes the format choice, and the visible row pass reads these three
health choices once before iterating the rows.

**Show health percentage** defaults off. The independent normalized
`bossShowHealthPercentage` boolean shares preview, Confirm/Cancel/discard,
profiles and both resets; missing/invalid values and resets use false. On adds
a rounded whole percentage inside the existing white health label, for example
`35T / 70T (50%)`, or `50%` with current and maximum hidden. It uses full received
current/maximum values, clamps to 0–100%, and skips unavailable, nonfinite or
nonpositive maxima. The optional ratio cache keeps only the latest raw pair and
whole percentage. Off skips ratio work. Row fills, loss animation, health
visibility choices and enabled guardian-row ownership stay unchanged.

When either switch is off, the settings underneath it are dimmed and inactive.
The timer's preview, font controls and both mode columns fade together; an open
font menu closes. Their selected values are kept and become available again
when the custom display is enabled. The enable switches stay active.
Availability follows the current draft, including profile loads and Cancel.
The editor applies its existing 45% dimmed style only when availability changes,
without an animation updater or another saved choice.

**Font** and **Size** share one row below the timer switch, followed by
**Outline** and **Black shadow**. These choices apply to both timer captions.
Below them, **Regular runs** has four compact checkboxes and **Endless** has
three. Endless has no maximum zone time:

| Control           | Regular runs | Endless     |
| ----------------- | ------------ | ----------- |
| Run text          | On           | On          |
| Current time      | On           | On          |
| Maximum zone time | On           | Unavailable |
| Boss countdown    | Off          | On          |

Each mode's **Run text** controls only the translated `RUN` word. **Current
time** independently controls elapsed time; **Maximum zone time** independently
controls the regular run's limit. Turning both time components off with
**Run text** on shows the `RUN` word alone. Turning every left-caption component
off hides that caption. **Boss countdown** remains independent.

All choices preview immediately and save only with Confirm. Cancel, world
leave, logout and reload discard unconfirmed choices. Both full resets restore
the defaults above. Changing a choice does not move or scale the timer.

## Heroic level inside the bar

The live timer shows the received Heroic rank as a Bildad Roman numeral centered
vertically inside the pill. When both the run caption and boss countdown are
visible, the numeral stays **9.375%** from the left edge of the fill track, the
1:30 point of a 16:00 zone. With one or no captions, it sits below the first
visible attached affix and uses the same percentage when no affix is available.
Normal runs have no numeral. The atlas
contains I–X, made only from I, V and X; unavailable, fractional or unsupported
ranks hide the marker instead of displaying an old value. Tier colors move
from bright blue through steel blue and copper to red. Heroic VI–X use ember,
rose and plum tints, ending with a pale numeral on the darkest fill.

One static, transparent BLP cell supplies each marker, including its dark
outline. It stays visible in Performance Mode. Its horizontal center comes from
the affix owner's existing placement geometry when eligible. The percentage
uses `fillWidth * 3 / 32`. Very narrow bars keep the
complete 32-unit cell inside their caps. Proportional Layout scaling is
inherited normally. A valid positive native zone duration is still required;
it no longer determines the marker's horizontal coordinate. The existing timer
overlay owns the marker. A quarter-unit downward correction centers the visible
lettering rather than its padded texture cell.

The existing tenth-second/deferred timer sample reads `AZS_ZONE.heroic` through
the affix view's phase, zone-receipt and retired-publication gates. The rank
does not require an affix list or depend on that separate row's visibility.
Zone changes, run retirement, hiding, disabling and reload clear the marker.
Affix count, attachment, readiness and caption/Layout placement changes refresh
alignment through the existing bounds callbacks. No new coordinate polling or
gameplay reads are added. Artwork is prepared only on first visible Heroic use, with binding retries on
the existing sample and no animation, event, updater, option or saved state.
See [artwork and personal-use licensing](../third_party/HeroicNumerals-ARTWORK.md)
and [drawing costs](PERFORMANCE.md#static-heroic-numerals--2026-10-29).

## Heroic appearance and Endless

The timer uses the received `AZS_ZONE.heroic` rank to choose its appearance.
Normal runs keep the original blue fill. Heroic I adds scattered warm streams;
Heroic II moves to muted blue, III to warm copper, IV to crimson and V to deep
red. Heroic VI–X darken from ember red to near-black plum. The entire fill
changes together. Positive ranks above X use the Heroic V palette without a
numeral. Missing or invalid ranks use the neutral blue presentation.

The same accepted `AZS_RUN.endl` flag used by the captions selects Endless:
exactly `1` enables it, `0` selects regular mode, and unavailable or unaccepted
publications do not enable Endless. Passing the run duration alone never
selects a mode. Regular progress uses `AZS_GetRunTime` and the received native
duration, stepping the fill every two native seconds and clamping it at the limit.
Endless fills the bar completely while retaining the current tier's colors.
Captions and boss countdowns retain their own native times and settings.
Onyxia's Lair reuses the full-bar animation at the end of the whelp prelude.
The Lair caption keeps showing raid elapsed time in its existing format.

Regular mode keeps three right-moving stream lanes and the brighter end froth.
Heroic I–V progressively recolor the streams and foam and build up the glow and
stationary glints. VI–X keep the same rightward flow with fewer, slower streams,
fewer glints and a subdued crest. In Endless, one stream lane becomes small
moving glitter points while two broad lanes remain. Glints twinkle 20% faster,
and the active foam flecks spread across the fill while the crest stays at the
end.

One reusable effect pool handles rank and mode changes. The existing visible
reader accepts rank changes through the affix publication/retirement gates;
Endless follows the caption reader's accepted run flag. No level, clock,
difficulty, schedule or mode is synthesized or stored. Hiding, disabling,
run/zone/world retirement and reload clear active decoration and the numeral.
Performance Mode keeps the same tier fill and information while skipping all
cosmetic animation. See [PERFORMANCE.md](PERFORMANCE.md#heroic-run-timer) for
allocation, cadence and CI-only evidence limits.

## Hyper Mode reflection

A wide blue reflection sweeps from left to right across the full track in
Hyper Mode. Its soft 45° band passes behind the boss markers and Heroic
numeral. It works with Normal and Heroic palettes and carries into Endless.
Performance Mode keeps a faint stationary reflection in the middle.

The 0.143.0 executable publishes the already adjusted final-boss deadline.
Its zone writer at `0x145f406a0` and run writer at `0x145f3f500` each apply
the native half-time factor before formatting the deadline in seconds. The
13 native zones produce exactly 480, 540 or 600 seconds in Hyper Mode.
The effect requires a current `AZS_RUN.fin` with one of those values that
agrees with the displayed native limit. After reload, the timer's existing
`fin` fallback supplies the limit until a zone publication is available.
The native run clock and published boss deadlines continue to drive the timer.

## Heroic affixes

On the 0.125.0 API, the run timer shows the current run's Heroic affixes.
The selected **04 Rally and rupture** pictures use **02 Minimap bevel**:
square pictures inside the same gold background as the bottom-left minimap
button. The background retains its original gold, dark inset and clipped corners.
Hovering an icon shows the game's name and description in the active language.
In **Run timer**, **Affix icons below the bar** moves the attached icons
under the bar independently of the timer captions. Enable both below options
to place the icons and captions together. On the same side, the row sits to
the left of a single caption or between two captions. The timer's Layout
outline includes the attached row.

**Detach affix icons** gives the row its own **Heroic affixes** Layout handle
for moving, scaling and hiding. The below option dims while detached and
applies again when reattached. Both switches default off. Changes preview
immediately, **Confirm** saves them, and profiles retain both choices.
Existing detached positions carry forward and are reused when you detach again.

The view reads only received `AZS_ZONE.heroic`, `AZS_ZONE.affixes` and
`AZS_ZONE_UPDATED` after the timer controller's phase check. It preserves the
published English-key order and does not calculate a rotation from difficulty,
date or zone. Empty, unavailable or non-Heroic snapshots hide the row. Unknown
future keys retain their exact label and use the native skull inside the same
gold square, without borrowing another affix's description. Duplicate keys display once.

`AZSZONE` clears old presentation and schedules acceptance after native parsing
and the existing new-run handshake. Observed run regressions, inactive phases,
world leave/logout and reload retire the accepted snapshot. A retained old
packet stays blocked until its identity/stamp changes or a fresh zone receipt
arrives. Disabling the custom timer hides its affixes, while re-enabling can use
the current run's snapshot. Shared tooltip hiding/editing/placement and owned
hover cleanup apply; polling never reclaims a foreign tooltip.

Each kind lazily uses one 25-by-23 hover frame and two textures: its
16-square picture and the existing minimap background. The picture is inset
inside the gold rails and shifted `25/29` units right to account for the
source's wider left shadow, rather than centered on that padded canvas.
Five-unit gaps match
the selected preview. One 256-by-64 lossless BLP atlas holds the three square
images. The background uses `(0,3)-(29,29)` from the 32-square
`minimap/LauncherBackground.blp`, without tinting, on BACKGROUND below the
ARTWORK picture. Both Performance Mode states share this static presentation.
The row height also supplies the attached Layout bounds. No label, animation, updater,
event registration, setting or SavedVariable is added. Hidden rows allocate
and paint nothing; successful bindings, labels, UVs and anchors are reused.
Failed artwork retries only on the existing tenth-second refresh.

[Artwork sources and preparation](../third_party/HeroicAffixes-ARTWORK.md#selected-04-and-runtime-preparation)
and [PERFORMANCE.md](PERFORMANCE.md#heroic-affix-row--2026-10-28) record the
source-level costs. CI-only mocks cover the extracted production view and
shared tooltip registry. Local work used source/diff review, artwork preparation
and pinned formatting; live delivery, hover appearance and rendering remain
unverified.

## Update work

With **PERFORMANCE MODE** on, regular and Endless runs retain the current
tier's static fill and skip every decorative
fill layer: foam, right-moving streaks, flecks, sparkles, red glints and glow.
Enabling the mode hides any already-active layers immediately. Native progress
continues in two-second steps; captions and informative markers remain.
Turning the mode off restores effects from the current accepted rank and mode.

The reader samples elapsed time near the next whole native second and at the
exact native zone limit. Native phase, run and visibility changes can request a
fresh sample. The boss countdown follows changes to the rounded `AZS_RUN.nb`
value. Both captions use native time through pauses and card selection.

Native boss schedule and relevant run publications request a refresh on the next
frame. The duration and schedule also have a one-second fallback. Phase and zone
changes, Show and reload request fresh data. The shared tenth-second pass still
updates encounter health, marker geometry, affixes and Heroic rank. Visible HUD
ownership and animation keep their existing cadence.
Boss debuffs read current native effects at ten Hz or a deferred publication;
hovering samples phase/effects immediately before opening the tooltip. Removed
slots clear before opening and changed debuff height reflows at that point.
No private countdown supplies remaining time.

The progress fill advances in two-second native run-time steps instead of changing
every rendered frame. Native pause/choice states therefore freeze progress;
native corrections and duration changes still take effect, and reaching the
limit fills the bar exactly even when that limit includes a fractional second.
The existing decorative flow/foam animation keeps its cadence and clips to the
same stepped fill edge. Captions, boss scheduling and marker state continue
using their original native inputs. No private timer or updater is added.

Caption formatting keeps only the latest rounded native times and final labels.
Unchanged values, options and language reuse those labels; disabled components
skip formatting. Option previews rebuild immediately from the latest native
values, while the existing visible refresh still checks scale and retries
unavailable font metrics. Retirement clears the accepted inputs without
recreating an already-empty formatting record on every poll.
The formatting record uses `captionCache`; the original `caption` field remains
the optional string used for localized font fallback during construction and
font previews.

Each blue-foam paint shares one current bar-height sample across its sixteen
pieces. Clipping, UVs, artwork and animation cadence remain unchanged. These
reduce source-level CPU work; the controlled timer-off result and remaining
native rendering leads are recorded in [PERFORMANCE.md](PERFORMANCE.md#movement-stutter-investigation--2026-10-28).

## Boss health loss

Normal mode uses the selected **04 Crimson echo** treatment: received damage
immediately changes the red fill and health number, while a subdued crimson
afterimage catches up over 950 ms. Performance Mode keeps the immediate health
update and hides the afterimage. These rules also apply to enabled guardian rows
in the boss-bar view; the separate Guardian tracker is unchanged.

The trailing edge uses `(1 - elapsed / 0.95)^1.45` easing and the existing white
WidgetStatusBar fill. Its intended RGB `(235,65,51)/255` tint and 0.74 preview
brightness are combined into one opaque tint. The strip therefore keeps the
same shaded appearance over native red or black underneath, instead of looking
like two differently bright loss bars. Only the recently lost section is drawn.
Another decrease samples the current eased edge before extending one trail,
so rapid damage never restores an already-drained
peak or allocates a per-hit effect. These are changes between accepted native
health publications, not reconstructed individual combat hits.

One texture is prepared lazily on a row's first visible normal-mode decrease,
on its existing plain overlay's BACKGROUND layer, below the gold bezel and health
text and above the native health fill. It is reused with the pooled row.
It stretches the same fill through the loss section as the selected simulation.
Successful artwork binding, tint and UV setup happen once; failed bindings retry
only while the trail is active. Active anchors and width use the shared
`T.GetLocalSize` edge measurement and skip unchanged writes. The native bar is
sized by opposite anchors: its raw `GetWidth` can already contain effective
scale, so using that raw span for local offsets places a trail inside the real
fill. Edge-derived local width keeps the trail's left boundary at current health
through UI/group scale and width changes, without changing native fill geometry
or UVs. No new frame, asset, setting,
SavedVariable, event or updater is added. The existing HUD reader paints only
active trails; an empty effect set returns before UI-clock or geometry reads.

Hiding, retirement, row reuse, changed identity/name/maximum, healing, reload and
actual Performance Mode transitions clear the trail and its comparison baseline.
Showing a row or leaving Performance Mode starts with current health, without
replaying hidden or suppressed loss. World/run retirement and disabling custom
boss bars use their existing row cleanup. Health captions, debuffs, viewport,
native health and native HUD ownership keep their existing behavior.

[WidgetStatusBar attribution](../third_party/WidgetStatusBar-SOURCE.md) and
[rendering costs](PERFORMANCE.md#boss-health-loss--2026-10-28) describe the reused
artwork and limits. CI-only mocks cover production effect and row lifecycles;
local work uses source review and pinned formatting, without tests or game runs.

## Width and encounter rows

The Run timer and Boss health Layout outlines have left/right center handles for width only, preserving font, icon and health-pill height. Their 296-unit outer defaults and 280-unit fills stay unchanged; side widths range from 120 to 1200, independent of proportional corner scaling. Width is saved in the existing Layout geometry with normal Confirm, Cancel/discard, profiles and reset behavior.

The run fill uses `runBar.layoutWidth`, derived from the actual root width minus its original sixteen-unit inset. Every scheduled skull uses `width * nativeSpawnTime / nativeRunLength`; the final skull stays at the fill's right edge. Width is part of the marker cache key. Native health, boss state and native time still own the values and marker state. Native StatusBar UV writes remain untouched.

The run timer shares the white World Quest skull with overhead boss markers.
Upcoming skulls draw at 17.1 units. Active skulls draw at 18 units with a red
contour that pulses in normal mode. Defeated bosses retain the faded skull and
green check. See [encounter artwork](../third_party/EncounterIcons-ARTWORK.md).

The existing 27 flow regions retain their speed, lane and phase, with spacing and wrap span reflowing to the new width. Foam and tier glints follow the filled portion. Ordinary forward steps update the fill immediately and let the effects catch up on the next eligible 20 Hz sample. Shrink, resize and completion reclip immediately. Pulse periods, colors and artwork stay the same, and wider bars reuse the existing pool. Hidden views defer cosmetic reflow until visible.

Boss health also has top/bottom handles for 1–40 viewport slots, with mouse-wheel access to further validated native entries. The `bossRows` display preference defaults to zero (automatic full list), copied by profiles and restored on resets. Full encounter validation and native HUD ownership remain intact. Visible health rows use the current group width, preserve end caps and text size, and wrap their eighteen-unit debuffs into the available columns. Debuff height remains part of the measured outline. No data, health value or boss is fabricated to fill empty viewport slots.

**Combine boss bars** in `/sdui` → **Encounters** → **Boss bars** is off by
default. On places every current boss beside the others in one row, sharing the
group's existing width equally: halves for two, thirds for three, and so on.
Enabled guardian and elite bars share that row too. Each bar keeps its own name,
health and loss effect. One remaining bar uses the full width. Names and health
captions stay inside their own segment, so narrow segments can truncate text.
Debuffs hide when a segment cannot fit one full-size icon. Widen Boss health in
Layout for more room.

**Elites in boss bar** is off by default. Enable it to show living elites
reported by the game after bosses and enabled guardians. Elite rows show
health and use the same stacked or combined layout. The game's debuff feed
covers bosses and guardians.

Enable **Detach guardian bars** or **Detach elite bars** to move that kind to
its own group. In **Layout**, use **Guardian health** or **Elite health** to
move, resize, scale or hide the detached group, even between fights. The
detached groups stack their rows. **Combine boss bars** applies to the rows
still in **Boss health**. Turning detachment off puts the rows back and keeps
their separate placement for next time. Both switches default off and share
the existing preview, Confirm, Cancel, profiles and reset behavior.

In **Boss bars**, set **Bar colors** to **Custom** to choose a separate fill
for bosses, guardians and elites. Click a swatch or enter a six-digit hex
color. **Default** uses the original red and keeps your custom choices for
later. Changes preview immediately and save with **Confirm**. The choices
follow the same profile and reset behavior as damage meter colors.

Both layouts apply the tint to visible pooled rows by native encounter type.
The loss strip follows the chosen color in normal mode and uses its existing
crimson tint in Default. The renderer decodes RGB on display changes and
reuses the existing fill, loss strip and refresh path.

Each detached group creates one container on first use. Both reuse the existing
encounter snapshot, row pool and update cadence. A row changes parent only
when it moves between groups. Hidden groups defer their row painting.

Combined mode ignores the saved vertical row limit, height dragging and wheel
scrolling. Turning it off restores the saved stacked viewport. The shared
outline includes the deepest debuff column. `bossCombineBars` uses the existing
display preview, Confirm, Cancel/discard, profiles and reset lifecycle; missing
or invalid values select off. Both Performance Mode states use the same instant
layout, retaining their existing loss-effect behavior.

Source inspection and pinned formatting do not establish animation appearance, input behavior, native rendering or FPS in the packaged client. No local tests or game execution were run.

## Replacement switches and native settings

The existing display normalizer also owns `customRunTimer` and
`customBossBars`, both default true. They share live preview, Confirm-only
saving, Cancel/discard, profiles and both full resets with the other choices.
They do not change either group's saved position, scale or Layout hidden flag.
Layout hiding is separate: an enabled custom view still holds its valid native
takeover while hidden.

Disabling a replacement clears its view and explicitly requests native
`clock` or `bosses` visibility through `AZS_SetHudShown`, corresponding to
`hudClock` and `hudBosses` in Options → Interface. This intentionally replaces
an earlier saved false with true. Current visibility is checked before writing,
the result is checked afterward, and incomplete restores retry through the
existing reader. Matching CVar events defer reapplication while off; synchronous
callbacks from addon writes cannot reenter the handoff. World entry reapplies
the selected off mode, including before run data has arrived.

Enabling again requests a deferred current-state refresh and retains the
existing received-snapshot/readiness gates before native takeover. Disabled
views skip clock/schedule or encounter/debuff getter and presentation work.
Clock-off also skips reload schedule handoff preparation. Shared phase/run
boundary observation, the tally, guardian tracker and waypoint foundation keep
their own lifecycles. No updater, asset, command, SavedVariable or native
game-preference snapshot is added to profiles.

## Boss health on death and restart

The official `AZS_GetPhase()` reports `dead` for a finished run. Boss health
rows retire in that phase and in `ready`, including their debuffs, hovers and
copied encounter entries. This uses run state rather than player health or a
character-death event, so a temporary co-op down does not independently clear
encounters while the run remains active.

Clearing once is insufficient: the same Lua VM can retain `AZS_UNITS` and its
finite `AZS_UNITS_UPDATED` timestamp through **Again?**. `AZS_GetBosses()` creates
a new result table from those retained units, so neither that timestamp nor a
different getter result establishes a new run. The existing reader now counts
`AZSUNITS` receipts and requires a publication after the retired boundary before
accepting encounters again. A new `AZSZONE` receipt, native clock regression or
world cleanup also retires the old list, covering retries where the addon never
observes the terminal phase. No native table is cleared or rewritten.

The zone, run and unit prefixes may arrive in separate frames. Unit receipts
after a new zone remain eligible while waiting for its run packet; the previous
run's retained `dead` phase cannot discard them. Late unit receipts while a
current run remains `dead` or `ready` stay retired. All getters still run through
the deferred reader, after the native parser has handled the publications.

Initial loading or a mid-run `/reload` can still accept a received native unit
snapshot once phase and metadata are valid. After a known retirement, the old
timestamp alone cannot reopen rows. A fresh valid empty snapshot remains valid
for native HUD takeover. Filtering, health values, row order, hidden/off policy
and captured native visibility restoration are unchanged. There is no documented
run identifier; the gate uses the official phase, zone receipt, raw run clock
and unit publications without estimating run identity from enemy health.

This adds two session-only receipt counters and one retirement flag to the
existing render state, with no event, updater, setting, SavedVariable or region.
Cleanup traverses active rows once per retirement; later inactive refreshes skip
encounter getters and repeated cleanup. Runtime retry behavior remains unverified.

## Caption settings lifecycle

The existing `SurvivorsDragonUiDisplay` table owns normalized
`runTextRegular`, `runTextEndless`, `runCurrentRegular`, `runCurrentEndless`,
`runMaximumRegular`, `bossCountdownRegular` and
`bossCountdownEndless` booleans. Explicit valid choices are retained; missing or
invalid values use the defaults above, with one compatibility exception.

For either missing or invalid `runText` choice, a valid boolean legacy
`SurvivorsDragonUiRunFont.showText` supplies the fallback; otherwise it is on.
An explicit new mode choice takes precedence. The legacy field no longer
controls the boss countdown or acts as a shared master switch.

The obsolete `runMaximumEndless` field is no longer a supported setting. Any
old saved value is ignored by the timer and omitted when the existing display
normalizer saves confirmed choices.

All seven choices use the existing display draft, notification, Confirm,
discard and reset paths. The compact checkboxes have measured fourteen-language
captions and no description rows. Font preferences retain their existing save.
No SavedVariable, command or gameplay persistence is added.

## Native countdown data

The owning [API reference](AzerothSurvivors-Addon-API.md#azs_run-the-run-right-now)
defines `AZS_RUN.nb` as seconds to the next boss in regular and Endless modes,
with `-1` for none. The renderer uses that value directly after native phase
acceptance and receipt of a current run snapshot. Explicit `endl == 1` selects
the Endless preference; `endl == 0` selects the regular-run preference. Unknown
or missing mode flags do not select a boss-countdown preference.

A finite nonnegative `nb` is rounded up and shown with the existing translated
`BOSS IN: %s` caption and unpadded minutes, such as `5:00`. Zero is valid.
Missing, negative or nonfinite values hide the countdown. No deadline is
estimated from schedules, elapsed time, the final-boss limit or defeated bosses.
Native updates retain pause and spawn timing.

Packet handlers still defer native data reads until OnUpdate. A new zone clears
the displayed countdown immediately and suppresses old run data until a run
packet arrives after the zone boundary. Clock release, world leave, logout and
reload cleanup clear either mode's countdown through the same helper. Font
and display previews reapply the current mode's choices to cached formatted
caption strings, so previewing another choice cannot revive disabled text.
These strings supply no private clock or gameplay snapshot and are cleared on
a new zone and clock release.

## Caption placement

With all regular-run components enabled, the left caption reads
`RUN current / maximum`. Turning **Run text** off removes only the word,
leaving `current / maximum`. One enabled time component appears without a
slash: `RUN current` or `RUN maximum` with the word enabled, otherwise just
`current` or `maximum`. An explicitly enabled regular maximum stays visible at
and beyond the zone limit.

Endless independently shows the `RUN` word and current time; it never shows a
maximum zone time. A word-only caption is valid in either mode.

When both captions are visible, the time caption uses the pill's left edge and the boss
countdown uses its right edge. If only one caption is visible, it is centered;
this includes a boss-only display when **Run text** and **Current time** are
off, with **Maximum zone time** also off for regular runs.

Both labels and the font preview reuse the pooled segmented renderer, with
minutes, colon and seconds on the same baseline. Measured overflow separates
long translated captions and extends only the shared edit bounds; it does not
resize the pill or save new geometry. Font, visibility, native clock takeover,
fill animation, boss markers and the reload-only schedule handoff retain their
existing ownership.

## Evidence

Implementation follows the supplied API's native `nb`, `endl`, `clock` /
`bosses` HUD parts and existing phase-first lifecycle. The replacement switches
received manual source/diff review and pinned formatting. Local tests,
standalone validation and addon/game execution were not run; live rendering and
native preference handoff remain unverified.

The death/retry fix also consulted
`AzerothSurvivorsRE/docs/analysis/addon-bridge-0.109.0.md` for the historical
same-VM **Again** lifecycle. That older target is supporting evidence only.
Read-only inspection of the installed executable, SHA-256
`7e3e3f9558de1d87e615592c7b5d83f00de393ac8efa4e67d8f9b634ed07d6bf`,
confirmed the embedded `AZS_GetPhase` getter at file offset `120338879`,
`AZS_GetBosses` at `120342363`, and `AZSUNITS` parser at `120351145`. They read
`AZS_RUN.ph`, rebuild boss/final rows from `AZS_UNITS`, and replace that unit list
and receipt timestamp on publication. The supplied
[API reference](AzerothSurvivors-Addon-API-2026-10-22.txt) defines `dead`, the
once-per-run zone publication and unit spawn IDs scoped to a run. Source review
and formatting do not establish live death/retry or packet-delivery behavior.
