# Handoff: Momentum (iOS) — main design v2

> Developer-facing spec for building **Momentum** in **SwiftUI**. It replaces the
> earlier handoff (`design_handoff_momentum_app/`), which describes a superseded
> design — don't build from that one.
>
> This README plus the prototype files listed in §15 are the source of truth.
> Where the README and a prototype disagree on a measurement, the prototype wins;
> where they disagree on behaviour, this README wins (prototypes use scripted data).

---

## 0. TL;DR for the implementer

- **What it is:** a goal app that surfaces the right goal at the right *moment*.
  Goals have weekly targets; **Moments** (conditions: place, time, weather,
  calendar gap, Focus, mood) decide *when* goals are offered; **Themes** decide
  *what kind* a goal is (colour, icon, analytics, paired apps).
- **Look:** "Glow" — warm paper background, pastel category gradients, heavy
  Inter Tight (or SF Pro at the same weights). Dark mode is a starting point only.
- **Core loop to build first:** Onboarding → Today → Goal detail → Session
  (single or intervals) → Session complete → Weekly review.
- **Then:** Screen Time features (paired apps, after-meeting lock, wind-down),
  calendar-triggered nudges, insights, widgets/Live Activities.
- **Prototypes are React/HTML references, not code to port.** Recreate natively.
- **Scripted, not real:** the ranking, moments, insights and sample data in the
  prototypes are hard-coded. §11 proposes the real engine.
- **Read §13 (Not designed yet)** before inventing anything — stop and ask instead.
- **§17 Goal editor** — sentence builder with a rhythm token, an "If you miss
  one" line, moments + limits, and an intervals editor (mixed timer / counter
  steps, repeat groups). Supersedes `Goal Editors.html`.
- **§20 Completion toasts** — the planner bar grows into the toast, Dynamic
  Island style: a compact "done for today" state, and a warm "That's today
  done" when every focus goal is satisfied.
- **§19 Moment builder** — the whimsical, full-screen moment editor: a living
  scene, tap-to-add stickers, a sentence of tokens, auto name and a
  "how often" gut check. Replaces the plain form in §13.
- **§18 Focus & capacity** — how 20 goals stay manageable: Focus / Ticking over /
  Resting states, a capacity meter (not a cap), a weekly focus pick, rest
  suggestions, max 2 Catch up badges.
- **§16 Scenarios** are the acceptance tests: eleven real goals the model,
  ranking and notifications must handle (quotas, either/or slots, counts,
  chained goals, critical fixed times…).

---

## 1. What changed from the old handoff

| Area | Old (superseded) | Now |
|---|---|---|
| Onboarding | 6-step Glow flow | Alt's flow in Glow: welcome cards → swipeable intro pager whose card morphs into a phone ("Same goals. Different moment. Different order.") → 7 setup steps → paywall v2 |
| Today | Big hero cards + "why" chips, at-a-glance briefing | **Today v3**: moment header, day strip, ranked top 3 (hero + 2 compact), "Waiting on a moment" list, planner bar |
| Tab bar | Today · Stats · (+) · Log · Me | **Today · Goals · Stats · Me** + new-goal button. Log moved into Stats |
| Session | Full ring | **Now playing v2**: full ring for single blocks; for intervals the ring shrinks into the header and a setlist takes over |
| Goal detail | Glow card + "why now" | Glow layout, **weekly** numbers (Alt), "Momentum noticed" insight (TR) |
| When goals surface | Contexts / rule builder | **Moments** (saved condition sets, can include whole themes) |
| Motivation | Streaks | **No streaks, no points.** Weekly targets, pace, catch-up |
| Paywall | StoreKit SubscriptionStoreView build | Personal-proof hero + plan picker (StoreKit 2 underneath) |
| New | — | Paired apps, after-meeting meditation lock, wind-down, morning recap, insights, portfolio Stats, notification policy |

---

## 2. Using the design files

All files live in the Momentum design project. Open the pages in the claude.ai
canvas, or locally in a browser (they load React + Babel from unpkg).

| Open this | For |
|---|---|
| `Momentum.html` → section **"Momentum — main design"** | The main prototype (two artboards: with and without onboarding) plus standalone screens: recap, goal detail, review, stats, paywall, nudge, dark mode |
| `design_handoff_momentum_v2/prototype/Main.html` | The same main-design artboards on their own, nothing else |
| `Meditation Moments.html` | Calendar-triggered nudges + the optional lock while a nudge waits |
| `Paired Apps.html` | Apps that unlock only for the duration of a goal in their theme |
| `Wind Down.html` | Screen-free hour before bed |
| `Scenarios.html` | Real goals the system must handle (incl. #11 meditation on WFH days) |
| `Glow Design System.html` | Token reference |
| `App Icon.html` + `AppIcon/` | Icon and exported sizes |
| `Inspiration Index.html` / `Archive Index.html` | Where ideas came from / superseded work. **Not to build.** |

Code behind the main design (read for exact spacing, colours, timing, state):

| File | Contains |
|---|---|
| `glow-kit.jsx` | Tokens (`THEME`, `ACCENT`, `INK`…), category glyphs, `StatusBar` |
| `goals-data.js` | Category names (`CATS`) used for labels |
| `onboarding-alt.jsx` | Onboarding: welcome, intro pager + morph, setup steps, permissions |
| `today-moment.jsx` | Today v3, day strip, tab bar (`TabBar4`), planner bar, play buttons, sample goals + moments |
| `session-v2.jsx` | Now playing v2 (single / intervals) |
| `main-app.jsx` | App shell + goal detail, goals/moments tab, stats, review, me, session complete, recap, paywall v2, nudge, insights, dark previews |
| `planner-sheet.jsx` | Planner sheet (opened from the planner bar) |
| `design-canvas.jsx` | Prototype scaffolding only — **not part of the app** |

---

## 3. Product model

### 3.1 Concepts

- **Goal** — the thing to do. Has a theme, a **weekly target in minutes**, a
  default **session length**, optional **intervals**, optional **limits**
  ("only before 09:00"), a **screen-free** flag, and belongs to **moments**.
- **Theme** — what kind of thing it is (Movement, Learning, Creative,
  Mindfulness, Chores, Focus, Side project). Drives colour, icon, analytics,
  planner filtering, ranking balance, default moment suggestions, and **paired
  apps**. Picked automatically at creation, editable, never required setup.
- **Moment** — *when*. A named set of **conditions** plus the goals it includes.
  Goals join a moment individually **or via their theme** ("All Chores"), minus
  exclusions. **Triggers live only on moments.**
- **Weekly target & pace** — progress is minutes this week vs target. *Behind*
  (below ~40% of the expected pace) shows **Catch up**.
- **Session** — a timed run of a goal. Single block or intervals.

Rules that keep this unconfusing:

1. A goal is in a moment if added individually *or* its theme is included,
   unless excluded.
2. Goal detail always says why: "Waits for: Rainy evening at home (via Chores)".
3. Goals never carry triggers — only *limits* (constraints like "mornings only").
4. Theme settings contain only colour, icon and paired apps.

### 3.2 Conditions a moment can use

| Condition | Source | Notes |
|---|---|---|
| Place (home, desk, gym, out) | CoreLocation region monitoring | Max 20 regions per app; geofence entry is how "You just got home" fires |
| Time of day / days | Clock | Windows, e.g. "after 18:00", "weekdays" |
| Weather | WeatherKit | Dry / rain / sun / temperature bands |
| Free gap | EventKit | Start/end times only; titles never read for logic |
| Focus mode | Focus filters (`SetFocusFilterIntent`) | App is told which Focus is on; can't turn Focus on |
| Activity rings | HealthKit | Exercise minutes so far today |
| How you feel | In-app mood (session complete) | "Drained" → short versions only |
| Bedtime proximity | HealthKit sleep history / Sleep Focus / manual | For wind-down |

### 3.3 Sample data (prototype)

Goals in `today-moment.jsx` → `GOALS`: Morning run (Movement, 90 min/wk, 30-min
sessions, **intervals**), Guitar practice (Creative, 60/wk, 20), Kitchen ten
minutes (Chores, 50/wk, 10), Meditate (Mindfulness, 70/wk, 10), Spanish
(Learning, 60/wk, 10), Read one chapter (Side, 105/wk, 15).
Moments in `MOMENTS`: 06:40 time of day, 12:35 Focus, 17:05 location, 18:41
weather, 21:30 wind down — each with ranking `order`, per-goal `reason` text,
`why` chips, `chips`, sky gradient.

### 3.4 Target kinds (required by the scenarios — §16)

The prototypes only show **minutes per week**. The model must also carry:

| Kind | Example | Progress shown as | Behind / catch-up rule |
|---|---|---|---|
| `minutesPerWeek(n)` | Guitar 60 min/wk | "20 of 60 min" + bar | below ~40% of expected pace |
| `sessionsPerWeek(min, stretch)` | Nurosym 3–5×/wk; Dermadry 5×/wk (min = stretch) | "2 of 3 · stretch 5" | only against `min`; sessions above `min` are offered as gentle extras, never catch-up |
| `daily(minutes?)` | Meditate daily 10 min; 10-min clean | "Today ✓ / 4 of 7 this week" | missed only at end of day, never mid-day |
| `mostDays(perWeek, minutes)` | Read before bed, most nights, 15+ min | "5 of 7 nights" | forgiving: behind only if the week can no longer reach `perWeek` |
| `countPerDay(n, spacingMinutes)` | Water 8×/day, ~2 h apart | ring "3 of 8" | the next prompt is due `spacing` after the last log; never several at once |
| `opportunistic` | Walk when the weather's good | "Last: Tue" | never behind, never missed, no catch-up |
| `fixedTime(hh:mm, critical)` | Medication 21:00 | "Due 21:00 / Done 21:04" | see §7 exception for critical goals |

A session can also be **logged without a timer** (tick / "Add entry") for
count and checkbox-style goals. Minutes still accumulate when a duration exists.

---

## 4. Design tokens

Source: `glow-kit.jsx`. Exact values.

### 4.1 Neutrals & type

| Token | Value | Use |
|---|---|---|
| `INK` | `#1C1C1E` | Primary text, dark controls |
| `INK_SOFT` | `#6E6E73` | Secondary text |
| `INK_DIM` | `rgba(28,28,30,0.28)` | Tertiary, hairlines |
| `PAPER` | `#F4F4F7` | App background |
| `PAPER_2` | `#E7E7EC` | Secondary surface, tracks |
| Hairline | `rgba(28,28,30,0.08)` | Borders |

Type: **Inter Tight** (or SF Pro, keeping weights). Headings 800, labels 800
uppercase with ~1.4 letter-spacing at 10–11 pt, body 500–600. Numbers use
tabular figures (`.monospacedDigit()`).

### 4.2 Accent ("Sunset")

`linear-gradient(135deg, #FF9D8E 0%, #ED7A9C 50%, #C580DD 100%)` — primary CTAs
(paywall, recap, review), the new-goal button, the app icon.

### 4.3 Theme gradients (135°, 3 stops) + ink + tint

| Theme key | Stops | ink | tint |
|---|---|---|---|
| focus | `#FFC79A` `#FF9D8E` `#ED7A9C` | `#4a1f23` | `#FFE4D2` |
| learn | `#CCB6FF` `#9D9CF5` `#84A6F0` | `#231a52` | `#E3D9FF` |
| move | `#A8EFC9` `#8FDFD0` `#82C7DE` | `#16402f` | `#D4F2E0` |
| create | `#FFDC8A` `#FFB47C` `#F08B97` | `#4a2a0e` | `#FFEBC1` |
| meditate | `#B6D6FF` `#ACBBF5` `#BAA0EB` | `#1a2a52` | `#D6E5FF` |
| chores | `#CFE8AE` `#B0DAA8` `#93D2BB` | `#22401f` | `#DEEEC4` |
| side | `#FFB6D2` `#EE93C7` `#C580DD` | `#42143a` | `#FFCAE0` |

**ink** = text/controls on the gradient and the solid play button; **tint** =
light fills (row icons, selected states).

### 4.4 Shape & elevation

Cards 16–18 pt radius (hero 24, goal-detail card 26, session sheet full-bleed).
Soft shadow `0 1px 3px rgba(60,40,30,0.12)`; hero `0 14px 30px rgba(60,40,30,0.18)`.
Liquid-glass bars: `.ultraThinMaterial` + white 0.5pt rim.

### 4.5 Play buttons (decided)

- **Top three on Today** (hero + compact) and goal detail: **solid theme ink**
  circle, white triangle (Glow's original).
- **On white** (waiting rows, Goals tab): **theme gradient** circle, theme-ink
  triangle, white 2–3pt rim, soft shadow.

### 4.6 Dark mode (starting point only)

Two directions from the TR themes, recoloured: **Tide** (`#0b2228 → #081316`)
and **Graphite** (`#1b1b1e → #0f0f11`). Surfaces `rgba(255,255,255,0.06–0.07)`,
text `#eaf6f6` / `#f2f2f4`. **Theme gradients and the sunset accent stay the
same in both modes.** Only Today is mocked (`DarkPreview`). Full dark mode is
**not designed** (§13).

---

## 5. App shell & navigation

- **Tab bar** (custom overlay, not stock `TabView` chrome): Today · Goals ·
  Stats · Me, plus the sunset **new-goal** button. Liquid glass, floats 22 pt
  above the bottom, sliding lens under the active tab. (`TabBar4`)
- **Planner bar** (Today only): glass pill above the tab bar with chips — time
  (Any), current weather, All themes — and a dark filter button. Any of them
  opens the **planner sheet** (`PlannerSheetScreen`).
- **Overlays** (full-screen, slide up): goal detail, Now playing, session
  complete, weekly review, morning recap. Use `.fullScreenCover` / a navigation
  stack; Now playing has a minimise button that returns to the tab.

---

## 6. Screens

Each entry: purpose · layout · states · interactions · source.

### 6.1 Onboarding — `onboarding-alt.jsx` (`OnboardingAltApp`)

**Welcome** (dark `INK` background): title "Welcome to your Momentum" + "What do
you want to do more of?", then three rails of drifting goal cards (each a theme
gradient: name + minutes/week), then the example card ("Run for 30 minutes ·
3 slots · 90 minutes a week", sunset), "Tap a card to start with it, or **type
your own**", and at the bottom "How does this work?" / "Skip". Every rail has a
dashed **Something else** card. Reduced motion: rails stop.

- Tap a card → the goal is **carried** into the intro, which opens on its last
  page with the user's goal as one of the reordering cards (tag "YOURS"), copy
  "How it works · with your goal", CTA "Plan my {goal} week" → step 2.
- "Something else" / "type your own" → step 1 (type a goal).
- "How does this work?" → intro page 1. "Skip" → app.

The "Streak lost · 12 days" chips on intro page 1 are deliberate — they show
what *other* apps do wrong. Momentum itself never shows a streak.

**Intro pager** (5 pages, one continuous `pos` 0…4 that follows the finger):
- One **hero card** reshapes between pages (rect, tilt, radius) and cross-fades
  its content: missed-goals checklist → weekly Run goal → the week re-planning
  around a missed Wednesday → live timer → on page 5 it grows a dark frame and
  becomes a **phone** standing in a changing sky.
- Two **satellite chips** per page fly in at different speeds with vertical and
  rotation drift (Callsign-style). Copy slides 70 pt and fades; page dots stretch.
- Release snaps by velocity; arrow keys work; buttons animate 620 ms ease-out
  (quartic). Back on page 1 → welcome. Skip → step 1.
- **Page 5 — the morph:** the sky cross-fades through five moments (time of day,
  Focus, location, weather, mood), each with sun/rain. Above the phone, the
  moment is written large (type pill, big time, place · weather, moment name,
  chips). Inside the phone, the **same three goals re-rank** with animated
  position/size; the top one becomes a gradient card with Start. Headline:
  "Same goals. Different moment. Different order."

Build this with a single `@State var position: CGFloat` driven by a
`DragGesture` + spring, and derive every element's frame from it
(`matchedGeometryEffect` is not needed — interpolate explicitly).

**Setup steps** (progress rail of 7):
1. *What do you want to do more of?* — text field + suggestion chips + times/week stepper.
2. *Your week, in slots* — 7 day bars; tap a slot to miss it and watch it move
   to the next free day.
3. *Anything else?* — optional second goal from a list.
4. *Four permissions, four reasons.* — Location, Calendar, Weather, Apple Health,
   each with a reason line, toggle, and an example of the moment it unlocks
   (struck through when off). A live footnote explains what's lost when one is
   off. Apple Health off by default. Separate **Notifications** row below.
   CTA "Suggest my moments" / "Continue with 3 of 4".
5. *Location, time of day, how you feel* — suggested moments, keep/discard.
6. *Better than last week* — this week's planned minutes vs the last three weeks.
7. *Your moments are live* — summary → "Go to Today" → paywall v2 → app.

### 6.2 Morning recap — `main-app.jsx` (`RecapV2`)

"Friday · good morning" · **"Yesterday you finished 3 of 4."** · coaching line ·
a row of goal tiles (✓ / ✗) with "Missed: Guitar practice — now today's first
pick ↓" · **Today's plan** (first card is the catch-up goal in its gradient with
a CATCH UP tag and the reason) · "Start my day" (sunset) · "Adjust the plan".

**When it shows (rules, not a screen):**
- **Full screen** only when the first open of the morning (before ~11:00) is a
  plain app-icon launch **and** the plan changed because of yesterday.
- **Banner** on Today ("Yesterday 3 of 4 · Guitar leads today ›", tap to open)
  for every other morning open, until midday. *(Banner not yet mocked — §13.)*
- Launched by a **notification action / widget / Live Activity / deep link** →
  go straight to that intent; the recap is only a banner later. An action launch
  uses up the day's full-screen recap.
- Not right after onboarding. Setting in Me: Full screen when the plan changes
  (default) / Always banner / Off.

### 6.3 Today v3 — `today-moment.jsx` (`TodayMomentApp`)

Top to bottom, in a scroll view over a sky gradient that matches the moment and
fades into paper:

1. **Moment header**: type pill (LOCATION, WEATHER…), big time (46 pt, 800),
   place · weather, moment name (22 pt), condition chips.
2. **Day strip**: the rest of the day 06–22. Meetings as grey blocks (times
   only), past dimmed, a now marker, weather icons where it changes, free gaps
   tinted with the goal that fits (first three gaps → ranks 1–3). Tap a gap to
   see what fits; default line: "Now → 17:30 · 25 min free · Guitar practice fits
   · next busy 17:30". Titles are an opt-in setting.
3. **Hero (rank 1)**: "1 · BEST RIGHT NOW", name (26 pt), why chips, CATCH UP if
   behind, "Unlocks Podcasts & Audible" if the theme has paired apps, weekly
   pace ("20 of 60 min this week" + %), solid play button. ~204 pt tall.
4. **Two compact cards (ranks 2–3)**: rank + glyph (+ CATCH UP), name, reason,
   session length, small unlock chip, solid play.
5. **Waiting on a moment**: remaining goals as white rows — tint icon, name
   (+ CATCH UP), reason (+ key icon "unlocks Podcasts"), minutes/target, gradient
   play button (start anyway).
6. Footer: "Nothing else fits right now. Momentum stays quiet until a moment does."

**Behaviour:** every goal is one view that moves between hero / compact / row
slots when the ranking changes (animate frame; cross-fade the three content
layouts). Tap a card → goal detail. Play → Now playing. In the prototype,
tapping the header steps through moments — **demo only, remove in the app**.

### 6.4 Goal detail — `main-app.jsx` (`GoalDetailV2`)

Glow layout: paper background; top bar (back · GOAL DETAIL · more). **Goal card**
(gradient, 26 radius, big faded glyph watermark): theme icon tile + "MOMENTUM /
{theme}", badge **CATCH UP / ON PACE** (replaces the old streak), name (30 pt),
weekly progress bar, "33% OF THIS WEEK · 20 / 60M", stats **This week /
Target / Sessions (1 of 3)**, paired-apps chip. Then **START SESSION** (theme
ink, 60 pt), tiles **Add entry / Skip today / Edit goal**, "40 min left this
week · about 2 sessions of 20 min". Then: **Momentum noticed** insight (§6.12),
this week's bars, **Waits for** (moments, with "via {theme}"), intervals summary,
"Unlocks while you work".

### 6.5 Now playing v2 — `session-v2.jsx` (`NowPlayingV2App`)

Full-bleed theme gradient.

- **Single block**: minimise · theme · (list button if intervals); title +
  "Target 20m"; **280 pt ring** (12 pt stroke) with last week's ghost arc +
  marker; centre: elapsed (56 pt), "% complete", "▼ 7 min to last Tue"; controls
  stop / **pause (90 pt solid)** / add time; coach line.
- **Intervals**: opens on the full ring, then after ~1.4 s the ring **shrinks
  into the header** (64 pt, top-left, elapsed inside, goal name beside it) and
  the **setlist** slides up: a "Now" card (interval name, hint, its own countdown,
  progress bar, "1 of 6", "Next: …"), then every interval (✓ done + struck,
  current highlighted with time left, upcoming with lengths). The add button
  becomes **skip to next interval**. Tap the mini ring → expand; list button →
  shrink. One ring view interpolates size/position (no swap).
- **Paired apps**: pill "Podcasts & Audible unlocked until you finish" (paused:
  "lock again if paused 2 min").
- Stop → session complete. Minimise → back to the tab (a mini player / Live
  Activity takes over — §13).

### 6.6 Session complete — `CompleteV2`

Theme icon disc, "{Goal} done", "+N min · X of Y this week", **How did it feel?**
(Drained / Okay / Good / Strong / Flow — feeds the mood condition), "{apps}
locked again…" for paired themes, "Back to Today".

### 6.7 Goals tab — `GoalsTabV2`

Segmented **Goals | Moments**.
- *Goals*: summary tiles (this week, % of targets, active), then each goal: theme
  tile, name + BEHIND / ON PACE, "x of y min (· intervals)", progress, gradient
  play. Tap → goal detail.
- *Moments*: each moment card: type, name, on/off toggle, condition chips, its
  first three goals + "{goal} first"; "+ New moment". **To add:** theme
  membership chips ("All Chores · 4 goals") and exclusions (§13).

### 6.8 Stats — `StatsV2`

Portfolio card: "Focused this week" total (40 pt), "▲ 18% vs the period
before", sunset-gradient trend line with fill + end dot, ticks, range control
**1W / 1M / 3M / 1Y**. Then the **Sunday review** card (sunset) and the **Log**
(recent sessions). Swift Charts: `AreaMark` + `LineMark`.

### 6.9 Weekly review — `ReviewV2`

Sunset header: "Sunday review · this week", **"You kept the momentum."**, total +
"+34m vs last week", day bars. Then a **Momentum noticed** card (compact), then
**Next week, per goal**: each goal with "x of y min · next week N min" and
**Lower / Keep / Raise** (lower ≈ ×0.75, raise ≈ ×1.15, rounded to 5).

### 6.10 Me — `MeV2`

Profile + plan status; **Signals Momentum reads** (Location, Calendar, Weather,
Apple Health, Notifications toggles); **Paired apps** summary; **Wind-down** row;
"No points, no streaks to defend." **Notifications settings not designed** (§13).

### 6.11 Paywall v2 — `PaywallV2`

Sunset hero: "Momentum Pro · 7 days free", **"95 minutes last week. Your target
was 90."** (use the user's real numbers when available, else a generic hero),
one line on moments. Free vs Pro table (moments, conditions, history/plan, paired
apps). Plan picker Annual £39.99 (£3.33/mo · save 44%) / Monthly £5.99. "Start
7-day free trial", "Continue with Free". Implement with **StoreKit 2** products
and your own view (or `SubscriptionStoreView` with a custom marketing header).
Prices are placeholders.

### 6.12 "Momentum noticed" insights — `Insight`

Pattern: **an observation, one suggested change, the chart that justifies it** —
never the nudge alone. Card with a sunset ✦, "MOMENTUM NOTICED", sentence with
the good part in green and the weak part in red, a question, **[change] /
Dismiss**, then (full variant) **completion by time of day** bars. On accept,
the card confirms the change. Appears on goal detail and the weekly review.
Example rules: completion by time-of-day skew; ignored nudges (3 in a row);
condition correlations (rain → chores). Health correlations are worded as
observations ("not medical advice").

### 6.13 Paired apps — `Paired Apps.html`

Link any apps / categories / websites (Apple's `FamilyActivityPicker`) to a
**theme** or specific goals. Locked by default; **unlocked only for the duration
of a session** in that theme; a pause > 2 min re-locks; finishing re-locks.
Shield outside a session: "{App} unlocks while you do chores" → **Start House
cleaning** / Not now. Screens: overview, theme settings (apps, which goals, pause
grace), shield, live demo. Momentum can't stop audio already playing.

### 6.14 Meditation moments / calendar-triggered nudges — `Meditation Moments.html`

A goal can be triggered by **a meeting ending with ≥ 15 min free** on WFH days
(no office/travel event). Max 2 calendar nudges/day; Later → next qualifying gap;
fallback at wind-down (2-min version). Optional **lock distractions** while the
nudge waits: chosen apps shielded until the user starts or taps Later; lifts at
the next meeting. Weekly review learns where it actually happens and suggests
moving the moment. *Designed; not wired into the main prototype.*

### 6.15 Wind-down — `Wind Down.html`

Opt-in. Bedtime from HealthKit sleep history (typical in-bed time, 14 nights),
the Sleep Focus (Focus filter), or set once. Window 30/45/60/90 min. Chosen apps
**rest** until 07:00 with a shield that offers a screen-free goal ("Instagram is
resting until morning. Something without a screen instead?" → **Start reading** /
**5 more minutes** once a night). Screen-free goals rank first on Today and run
**face-down** (Live Activity timer). Stats shows screen-free nights + an
observation insight. Don't double-shield apps already in Screen Time Downtime.

### 6.16 Lock-screen nudge — `NudgeV2`

One quiet notification per moment: "Quiet evening at home just landed · Home,
45 minutes free, nothing after. Reading is at the top of Today." Actions **Start
20 min / Not now**.

---

## 7. Notification policy

**Types:** (1) moment nudges with actions *Start N min / Later / Not today*;
(2) Sunday review, weekly; (3) running sessions use a **Live Activity**, at most
one silent "target reached".

**Never:** guilt ("You haven't…"), streak threats, paired-app notices, "we miss
you" (max one quiet check-in after a silent week), morning-recap push (opt-in only).

**Rules:**
- Daily budget **Gentle 1 / Standard 3 (default) / Hands-on 5**; the review doesn't count.
- ≥ 2 h between nudges; never two in one free gap; max 2 per goal per day.
  *Later* re-queues once; *Not today* silences the goal until tomorrow.
- Respect quiet hours and Sleep Focus; under Work Focus only goals marked allowed.
- Interruption level: nudges `.active`; review/check-in `.passive`; never `.timeSensitive`.
- **Auto back-off:** 3 ignored nudges for a goal → stop nudging it and raise an
  insight; 5 ignored overall → budget −1, mentioned in the review.
- Copy: lead with the moment, ≤ 2 lines, always actionable, no exclamation marks.
- **Critical fixed-time goals** (scenario 9, e.g. medication) are the only exception:
  they don't use the budget, may use `.timeSensitive`, and get **one** follow-up
  30 min after the due time if not logged. Still no guilt copy ("Medication · due
  21:00 · Mark taken"). The user marks a goal critical explicitly; **this is not
  designed yet** (§13).
- Track start-rate per type; under ~15% means it's spam — reduce it.

---

## 8. Launch & recap rules

| Entry | Result |
|---|---|
| App icon, first open of the morning, plan changed | Full-screen recap → Today |
| App icon, any other morning open | Today + recap banner (until midday) |
| Notification action button / widget or Live Activity button | Straight into the session; no recap |
| Tapping the notification body | Today scrolled to that goal, banner |
| Widget tap / deep link to a goal | Goal detail; banner when back on Today |
| Interactive widget starts a session without opening the app | No UI |

---

## 9. Data model (sketch)

See `Models.swift` alongside this README (in the design project it is stored as `Models.swift.txt` because the canvas can't serve .swift; rename it). Summary:

```swift
enum ThemeKey: String, Codable { case focus, learn, move, create, meditate, chores, side }

struct Goal: Identifiable, Codable {
  var id: UUID
  var name: String
  var theme: ThemeKey
  var target: Target                  // §3.4 — minutesPerWeek, sessionsPerWeek(min,stretch), daily, mostDays, countPerDay, opportunistic, fixedTime
  var session: SessionType            // .timer(minutes) · .intervals([IntervalItem]) · .tick — §17.5
  var linkedGoal: GoalLink?           // scenario 4 (absorbs)
  var limits: [Limit]                 // e.g. .onlyBefore(9*60), .days([.mon,.wed])
  var screenFree: Bool
  var nudgesEnabled: Bool
}
enum IntervalItem: Codable { case step(IntervalStep), group(times: Int, steps: [IntervalStep]) } // §17.6
struct IntervalStep: Codable { var name: String; var kind: Kind /* effort, rest */; var measure: Measure /* .timed(seconds) | .reps("10") */ }

struct Moment: Identifiable, Codable {
  var id: UUID; var name: String; var isEnabled: Bool
  var conditions: [Condition]
  var includedThemes: Set<ThemeKey>
  var includedGoals: Set<UUID>
  var excludedGoals: Set<UUID>
}
enum Condition: Codable {
  case place(PlaceID), timeWindow(start: Int, end: Int, days: Set<Weekday>)
  case weather(WeatherCondition), freeGap(minMinutes: Int), afterMeetingEnds(minGap: Int)
  case focus(FocusKind), ringsBelow(minutes: Int), mood(MoodBand), beforeBedtime(minutes: Int)
  case wfhDay, afterGoalCompleted(UUID, withinMinutes: Int)   // scenarios 11, 8
}
struct Session: Identifiable, Codable { var id: UUID; var goalID: UUID; var start: Date; var seconds: Int; var mood: Mood? ; var source: SessionSource }
struct Pairing: Codable { var theme: ThemeKey; var goalIDs: Set<UUID>?; var selection: Data /* FamilyActivitySelection */ ; var pauseGraceSeconds: Int }
```

Persistence: SwiftData (goals, moments, sessions, pairings, insight dismissals,
notification ledger). `FamilyActivitySelection` must be stored in an App Group
so the DeviceActivity / Shield extensions can read it.

---

## 10. Platform & architecture notes

- **Calendar triggers:** iOS won't run code at the moment a meeting ends. On
  launch, on `EKEventStoreChanged`, and in `BGAppRefreshTask`, compute upcoming
  qualifying gaps and **pre-schedule local notifications**; reschedule on change.
- **Location moments:** `CLLocationManager` region monitoring (≤ 20 regions);
  entry events wake the app briefly to evaluate and post a nudge.
- **Weather:** WeatherKit (entitlement + attribution). Cache hourly forecast.
- **HealthKit:** exercise minutes (rings condition), sleep analysis (bedtime
  inference, wind-down insight). Read-only.
- **Focus:** `SetFocusFilterIntent` to know the active Focus and let users mark
  goals allowed in Work Focus. The app can't toggle Focus.
- **Screen Time** (paired apps, after-meeting lock, wind-down):
  `FamilyControls` (individual authorisation), `ManagedSettings` (one named
  `ManagedSettingsStore` per theme / per feature), `DeviceActivity` monitor
  extension (schedules + safety re-lock), `ShieldConfiguration` and
  `ShieldAction` extensions (max two buttons; ShieldAction can't open the app —
  re-post a notification instead). **Apply for the Family Controls distribution
  entitlement early.**
- **Live Activities** (ActivityKit) for running sessions and face-down timers;
  Dynamic Island compact/expanded.
- **Widgets** with App Intents (iOS 17+): start session, tick checklist.
- **StoreKit 2** for Pro.
- **Background:** `BGAppRefreshTask` for re-ranking + notification scheduling.

---

## 11. Ranking engine (proposal — prototype is scripted)

For each goal, score = Σ weighted signals, then pick top 3; the rest go to
"Waiting on a moment" with the reason of their strongest *missing* condition.

```
score(goal, now) =
    w_moment  * best matching moment strength (all conditions true = 1)
  + w_pace    * behindness (1 − progress/expectedProgress, clamped)
  + w_gap     * fits current free gap (sessionMinutes ≤ gap)
  + w_time    * historical completion at this hour (from sessions)
  + w_balance * theme hasn't had time recently
  − w_recent  * did it in the last N hours / reached weekly target
  − hard filters: limits, Focus not allowed, conditions marked required
```

Reasons shown to the user come from the top contributing signal ("Home alone",
"20 min free", "Rained off until Thursday"). Keep it deterministic and
explainable; no ML needed for v1.

---

## 12. Accessibility & motion

Real buttons with labels on every icon-only control; Dynamic Type on all text;
contrast ≥ 4.5:1 (theme ink on gradients passes; white on pastel does not —
don't use it). Reduced motion: disable rails, morph sky cycling and card fly-ins;
keep state changes as cross-fades.

---

## 13. Not designed yet — stop and ask

- ~~Goal create / edit~~ — **now designed, see §17.**
- ~~Moment editor~~ — **now designed, see §19.**
- **Theme settings** screen (colour, icon, paired apps) beyond Paired Apps page.
- **Recap banner** on Today; **Notifications settings** screen (§7).
- **Mini player / minimised session** inside the app.
- **Widgets & Live Activities** — `Widgets & Live Activities.html` predates this
  design; needs updating.
- **Empty states, permission-denied states, errors, first day with no data.**
- **Full dark mode** (only Today mocked).
- **Planner sheet** still uses the older filter model — align with moments.
- **Add entry / Skip today / Edit goal** flows from goal detail.
- **Settings** (account, data export, privacy) and the after-meeting lock entry in Me.
- **Scenario-driven UI on Today / detail** (§16): count rings (water), linked-goal
  cards, critical fixed-time styling. The **editor** for all of them is designed
  (§17); Today and goal detail still need their variants.

---

## 14. Suggested build order

1. Tokens, theme gradients, glyphs, tab bar shell.
2. Data model + SwiftData + sample seed matching §3.3.
3. Today v3 with a stub ranking (fixed moments), day strip from EventKit.
4. Goal detail, Now playing v2 (single + intervals), session complete, Live Activity.
5. Goals tab, Stats, weekly review.
6. Onboarding (pager + morph last — it's the most motion work).
7. Ranking engine (§11) with real signals; notification scheduling + policy (§7).
8. Screen Time: paired apps → wind-down → after-meeting lock (extensions, App Group).
9. Insights, recap rules, paywall, widgets.

---

## 15. File index

Main design (in the design project): `Momentum.html` (section "main"),
`design_handoff_momentum_v2/prototype/Main.html`, `main-app.jsx`,
`today-moment.jsx`, `session-v2.jsx`, `onboarding-alt.jsx`, `glow-kit.jsx`,
`goals-data.js`, `planner-sheet.jsx`, `design-canvas.jsx` (scaffolding).
Goal editor: `Goal Editor v2.html` + `goal-editor-v3.jsx` (§17).
Many goals: `Focus & Capacity.html` + `focus-capacity.jsx` (§18).
Moments: `Moment Builder.html` + `moment-builder.jsx` (§19).
Toasts: `Toasts.html` + `completion-toasts.jsx` (§20). (`toasts.jsx` is the older, superseded ToastStudy.)
Feature pages: `Meditation Moments.html`, `Paired Apps.html`, `Wind Down.html`,
`Scenarios.html`, `Glow Design System.html`, `App Icon.html`,
`Widgets & Live Activities.html` (pre-v2, reference only).
Copies of all of these are in `design_handoff_momentum_v2/prototype/` so the
folder works on its own.
Swift sketch: `design_handoff_momentum_v2/Models.swift`.

---

## 16. Scenarios — acceptance tests for the model

`Scenarios.html` lists eleven real goals. Each stresses a different part of the
system. Treat this table as **acceptance criteria**: the data model, ranking
engine and notification scheduler must handle every row, even where the UI is
not designed yet. Write unit tests named after them (`testScenario01_Dermadry…`).

| # | Goal | Setup in v2 | Expected behaviour | Status |
|---|---|---|---|---|
| 1 | **Dermadry sweating treatment** — 5×/week, at home | `sessionsPerWeek(5,5)`; limit `.place(home)` | Only ranks when at home. Urgency rises late in the week if behind (Thu with 2 of 5 → catch-up). Missed days don't stack — the weekly count is the truth. | Model ✓ · UI ✓ (catch-up) |
| 2 | **Meditate** — daily, morning *or* evening | `daily(10)`; in two moments ("Morning", "Evening wind-down") | Skipping the morning silently re-queues for the evening. Missed only at end of day. No notification for the skip. | Model ✓ · ranking rule needed |
| 3 | **Nurosym session** — 3–5×/week | `sessionsPerWeek(3,5)` | Pushes toward 3 with catch-up urgency; 4–5 shown as "extra" with lower weight, never catch-up, never a nudge. | Model ✓ · "extra" label not designed |
| 4 | **Daily 10-min clean + bigger weekend clean** | Two goals, both theme Chores; `daily(10)` and `sessionsPerWeek(1,1)` limited to Sat/Sun with `linkedTo` | Two linked goals, not one goal with two rules. A weekend clean of ≥ 30 min **covers** (absorbs) one missed weekday clean that week. Both unlock Chores paired apps. | Model ✓ · link UI not designed |
| 5 | **Walk when the weather is good** | `opportunistic`; in moment "Dry evening" (weather + time) | Appears only when the moment fires, ranks high while it does, vanishes without guilt. Never missed, never in catch-up, never in the review's "missed". | Model ✓ · UI ✓ (waiting row) |
| 6 | **Stretching routine** — 6 stretches × 30 s | `daily`; `intervals` = 6 steps × 30 s | Now playing in **intervals** mode: mini ring + setlist, auto-advance, skip. Completion = whole routine. | Model ✓ · UI ✓ (Now playing v2) |
| 7 | **Drink water** — 8×/day, ~2 h apart | `countPerDay(8, 120)`; log with a tick, no timer | Progress ring "3 of 8". One prompt at a time, `spacing` after the last log; never eight at once. Counts toward the daily notification budget only if the user enables nudges for it (off by default). | Model ✓ · count UI not designed |
| 8 | **Physio after the gym** — 3 exercises × reps | Condition `.afterGoalCompleted(gym)` on a moment; intervals with `reps` instead of `seconds` | Appears only once Gym is logged that day (window 3 h), ranks first. Steps advance on "Done set", not on a timer. | Model ✓ · editor ✓ (§17.6) |
| 9 | **Take medication** — 21:00, non-negotiable | `fixedTime(21:00, critical: true)` | Top of Today from 20:30; time-sensitive notification at 21:00 + one follow-up at 21:30; excluded from budget/back-off (§7). Not shown in Stats charts by default. | Model ✓ · critical UI not designed |
| 10 | **Read before bed** — most nights, 15+ min, evening only | `mostDays(5, 15)`; limit `.onlyAfter(19:00)`; `screenFree` | Missing a night is fine. **No streak** (decided) — weekly "5 of 7 nights" instead. Ranks first in wind-down; runs face-down. | Model ✓ · UI ✓ (wind-down) |
| 11 | **Meditate on WFH days** — 10 min (or 2), after a meeting + 15 min free | Moment with `.afterMeetingEnds(minGap: 15)` + `.wfhDay`; optional lock | Max 2 calendar nudges, Later → next gap, 21:00 fallback with the 2-min version; optional distraction lock; review suggests moving the moment. | Model ✓ · UI ✓ (Meditation Moments page) |

Decisions the scenarios surfaced (already applied above):
- **No streaks** anywhere, including scenario 10; "most nights" uses `mostDays`.
- Opportunistic and "extra" sessions never produce catch-up or nudges.
- Critical goals are the single exception to the notification policy.
- Linked goals stay separate goals with an `absorbs` relation, so each keeps its
  own stats.

---

## 17. Goal editor v2 (create + edit)

**Prototype:** `Goal Editor v2.html` (in the design project and in
`prototype/`). Code: `goal-editor-v3.jsx`. It replaces every direction in the
archived `Goal Editors.html`. The sentence builder survives; the per-goal rule
cards (D4) are dropped because triggers now live on Moments.

Artboards: the recommendation card · interactive *describe it → editor* ·
Guitar (everyday) · Morning run (intervals) · Foot rehab (mixed intervals) ·
one artboard per scenario 1–11.

### 17.1 Layout (top → bottom)

1. **Top bar**: ✕ (close; confirm discard if dirty) · "NEW GOAL" / "EDIT GOAL" + goal name.
2. (New goals made from text) **"From '…' — tap anything to change it."** with a sunset ✦.
3. **① Goal & rhythm** card:
   - **Theme chip** (gradient tile + name ▾), with the caption "theme · picked for you". It opens a 2-column theme grid.
   - **The sentence** (§17.2), 26pt title + 22pt tappable tokens.
   - **Session line** under it (14pt): "each session [20 min]" / "each session, [6 × Run 4m / Walk 1m · 40 min]" / "logged with [a tick] — no timer".
   - **"IF YOU MISS ONE"** box (§17.3): a paper background and a dark round icon. It turns red-tinted (`#FDECEA`, red icon) for critical goals.
   - A footer row: the weekly load ("≈ 3h 30m a week", "56 a week", "no target") · "No streaks — weekly view".
4. **② When it shows up** (§17.4) — the moments the goal is in + "Only…" limits.
5. **③ The session** (§17.5–17.6) — Timer · Intervals · Just a tick.
6. **④ Extras** (§17.8).
7. **Bottom tray** (fixed, solid paper, with an 18pt paper shadow upward so content fades under it):
   - **"ON TODAY"** label.
   - The **live preview card** (§17.7).
   - **SAVE GOAL** (ink, 56pt, 18 radius).

   The scroll content needs ~200pt bottom inset.
8. **Picker sheets** slide up from the bottom. **The preview card rides on top of the open sheet** (10pt above it), so edits are visible while picking. Every sheet has a title + a dark "Done" pill. There's no separate confirm: changes apply live.

### 17.2 The sentence — grammar per rhythm

Tokens = theme `tint` fill, theme `ink` text, 11pt radius, 800 weight. Words
between them are plain 22pt ink. Every token opens a sheet.

| Rhythm (token text) | Sentence | Tokens → sheet | TargetKind |
|---|---|---|---|
| **a week** (minutes) | Guitar — [1h] a [week]. | minutes/week → DurationField + presets 30m–3h · "week" → rhythm | `.minutesPerWeek(n)` |
| **a week** (sessions) | Nurosym — [3–5] [times] a [week]. | count → stepper + **"Add a stretch"** toggle (second stepper "up to N×") · "times" → Sessions / Minutes | `.sessionsPerWeek(min, stretch)` (stretch == min when off) |
| **every day** | Meditate — [10 min] [every day]. | minutes → DurationField | `.daily(minutes)` |
| **most days** | Read — [15 min] on [most days] [5 of 7]. | "5 of 7" → stepper 2–6 | `.mostDays(perWeek, minutes)` |
| **times a day** | Water — [8] times [a day], about every [2h]. | count → stepper 2–16 · spacing → DurationField (15-min steps) + presets | `.countPerDay(n, spacingMinutes)` |
| **at a set time** | Medication — [at] [21:00] every day [important]. | time → presets/time picker + **Important** toggle; "important" is an ink-filled token, shown only when on | `.fixedTime(minuteOfDay, critical)` |
| **whenever it fits** | Walk — [whenever it fits]. | — | `.opportunistic` |

**Rhythm sheet ("How often?")** — six rows with a one-line description each:
- A week: "Sessions or minutes across the week. Best for most goals."
- Every day: "Once a day, whenever a moment fits."
- Most days: "A forgiving number of days — missing one is fine."
- Times a day: "Little and often, spaced through the day."
- At a set time: "Same time every day. Can be marked important."
- Whenever it fits: "No target. Shows up when its moment does."

When you switch rhythm, carry values across where they make sense (session
minutes, count), and default the rest:
- week: 3×, 20 min
- day: 10 min
- most days: 5 of 7, 15 min
- times a day: 8×, every 2h, session = tick
- set time: 21:00, session = tick (unless it's intervals)
- whenever: 30 min

### 17.3 "If you miss one" — copy (must match the rules in MomentumKit)

| Case | Copy |
|---|---|
| sessionsPerWeek, stretch > min | "Momentum pushes for **{min}**. Sessions {min+1}–{stretch} are offered as gentle extras — never catch-up." |
| sessionsPerWeek, stretch == min | "Missed days don't stack — the weekly count is the truth. It moves up late in the week if you're behind." |
| minutesPerWeek | "Minutes count wherever they land. Behind pace shows **Catch up**; no streaks." |
| daily | "Skip a moment and it waits for the next one. Only counts as missed at the end of the day." (+ " — with a **{n}-min** version at night" if a short version is set) |
| mostDays | "Missing a night is fine. Only behind when **{perWeek}** is out of reach this week." |
| countPerDay | "One reminder at a time, about **{spacing}** after the last. Never all at once." |
| fixedTime, critical | "Top of Today from 30 min before, an alert at **{time}** and one follow-up. Doesn't use your nudge budget." (red-tinted box) |
| fixedTime | "Moves to the top of Today around **{time}**. One quiet nudge if you allow it." |
| opportunistic | "Never missed, never in catch-up. It appears when its moment does and vanishes without guilt." |

Icons: ↗ stretch · ⟳ weekly · ◐ daily · ☾ most days · ◔ count · ! critical · ◷ fixed · ∞ whenever.

### 17.4 When it shows up

- **IN THESE MOMENTS**: chips (theme tint), each one a moment the goal belongs to. Theme membership shows a faded suffix ("Wind down *via Mindfulness*"). ✕ on a chip removes the goal from that moment. For theme membership, ✕ adds an **exclusion** (Moment rules 1–2, §3.1).
- **Empty states:**
  - no moments: "None yet — offered whenever it fits your day."
  - set time: "Its time is the moment — {time}."
  - times a day: "Spacing decides — no moment needed."
- **"+ Add to a moment"** (dashed chip) opens a sheet listing existing moments as toggles. The last row is "+ New moment for {goal}", which opens the Moment editor with this goal pre-included.
- **ONLY…**: limit chips + "+ Only when…" (dashed). Sheet options:
  - Only at home
  - Only before 09:00 / after 19:00 / a custom window
  - Weekdays only / Weekends only
  - Not during Work Focus

  Footnote: "'Only' rules are hard limits — the goal never shows outside them." These map to `Limit` (Models.swift). They are filters, never triggers.

### 17.5 The session — three types

Segmented control: **Timer · Intervals · Just a tick**.

- **Timer**: "One block of **{n}** in Now playing." (+ "· short version {n} min when you're drained or it's late" if set)
- **Just a tick**: "Tap ✓ on Today or the widget." For times-a-day: "Each tick counts one." Today's play button becomes ✓.
- **Intervals**: §17.6.

### 17.6 Intervals editor

- **Templates** (horizontal dashed chips; one tap replaces the routine):
  - Run / walk: warm-up walk 5m, then 6 × (Run 4m · Walk 1m), then cool-down 5m.
  - HIIT 40/20: 3m, then 8 × (40s · 20s rest), then 3m.
  - Pomodoro: 4 × (Focus 25m · Break 5m).
  - Stretch 6 × 30s.
  - **Foot rehab** (mixed): 10 toe-curl reps, then 2 × (Heel stretch 30s · Rest 10s).
  - Sets & reps.
- **Timeline bar** (24pt, 7 radius, 2pt gaps), segments proportional to time; a rep step counts as ~45s wide:
  - effort + timed: theme gradient
  - rest: `PAPER_2`
  - **counter steps: diagonal stripes** (ink / tint)

  Under it: "**14** steps · **40 min**" · "◷ advances on its own · # waits for 'Done'".
- **Rows**:
  - A step row has a kind dot (filled ink = effort, outline = rest), the name (effort steps 800 weight; rest steps soft and 600), a value pill (◷ 30s / # 10 reps, tinted for effort), and ›.
  - A **repeat group** has a 3pt ink left rule, "REPEAT", a − **× 6** + stepper (2–20), its child rows, and then "+ Timed · + Reps · + Rest" inline.
- **Add bar:** "+ ◷ Timed", "+ # Reps", "+ Rest", "+ ↻ Repeat". A new repeat holds Effort 60s / Recover 60s × 3.
- **Step sheet** (tap a row):
  - name field
  - **Effort / Rest-easy** switch
  - **◷ Timer / # Counter** switch
  - Timer: DurationField in seconds + presets 20s–25m. Counter: presets 5, 8, 10, 12, 15, 20 reps, 3 × 10, 3 × 12.
  - Delete step
- **Mixed steps are allowed anywhere** (the user's case: 10 reps, then 2 × 30s). In Now playing, timed steps auto-advance and **counter steps wait for "Done"** (the ring pauses on the step, and the skip control becomes "Done").
- **Session-line summary:**
  - all timed: "{times} × {work}/{rest} · {total}"
  - all counters: "{n} exercises"
  - mixed: a sequence, "10 Toe curls → 2 × Heel stretch 30s", truncated after two parts with "→ …"

**Storage (fits the existing model with two optional fields):**
- `Interval.repsTarget: String?`: nil means timed. When set, `IntervalTimerManager` waits for Done instead of counting down.
- `IntervalList.layoutData: Data?`: JSON of `[IntervalItem]` (Models.swift), so the editor can reopen repeat groups.
- On save, expand groups into flat `Interval` rows (orderIndex). The timer and Live Activity keep working on the flat list.
- Both fields are optional with no default migration, so they're CloudKit-safe.

### 17.7 Live preview card ("ON TODAY")

The same card as Today: theme gradient, glyph tile, title (+ IMPORTANT badge if
critical), a second line, and a play (▶) or tick (✓) button.

Second line = **progress · when it shows up**:
- **Progress** is real for existing goals. **New goals start at zero:**
  - "0 of 60 min this week"
  - "0 of 3–5 this week"
  - "0 of 7 this week"
  - "0 of 5 nights this week"
  - "0 of 8 today"
  - "Daily at 21:00"
  - "No target"
- **When it shows up** is a *future condition*, never a live status. It reads "Shows up when {phrase}", using the first moment, plus "+N" if there are more. Phrases are written per moment (e.g. "you get home", "between meetings on WFH days", "it's a dry evening"). Store a `phrase` on Moment, or fall back to "'{name}' lands". Other cases:
  - no moment: "Shows up when it fits"
  - times a day: "Spaced through the day"
  - set time: "Shows up around {time}"
  - critical: "Top of Today from {time − 30m}"

### 17.8 Extras

Rows with a tinted icon tile:
- **Linked goal** ›: "Covers one missed day of {goal}" (`GoalAbsorption`, default 1 day, ≥ 30 min).
- **Unlocks apps** ›: "{apps} open during {theme} sessions", or "Set per theme · {theme}". Opens the theme's paired apps.
- **Screen-free** (toggle): "Ranks first during wind-down, runs face-down".
- **Nudges** (toggle): "One quiet nudge per moment, within your budget". With a distraction lock: "Max 2 a day · lock distractions while one waits".
- **Mark as important** (toggle, set-time only): "For things that really can't slip — like medication". When on, the Nudges row becomes **Important alerts**: "Time-sensitive at the set time + one follow-up".
- **Auto-track from Apple Health** (toggle).

### 17.9 Duration input (all duration sheets)

A text field flanked by − / +, with preset chips underneath as suggestions.
Focusing selects all; it shows a 2pt ink focus ring. While typing it shows
"= 1h 15m", or in red "Try '35', '1h 15' or '1:30'".

Parsing (minutes fields; second fields in brackets):

| Input | Result |
|---|---|
| `35`, `35m`, `35 min` | 35 min [35 min in seconds — a bare number means minutes] |
| `1h`, `1h 15`, `1 hr 15 min` | 60 / 75 min |
| `1:30` | 90 min [1:30 = 90 s] |
| `90s` | 2 min (rounded) [90 s] |

Steps for − / +:
- minutes: 1 below 10, then 5
- seconds: 10 below 60, then 30
- spacing: 15
- weekly: 10

Clamp each field to its range.

### 17.10 Creation: describe it → editor

"What do you want to do more of?" · "Say it however you'd say it. Momentum sets the
rhythm — you check it." There's a text field + a sunset **Set up** button, and
"OR TRY ONE OF THESE" example chips (one per scenario).

The text is parsed **locally** into the editor (no confidence tiers — the "If you
miss one" line is the confirmation). Examples of the mapping:

| Phrase pattern | Rhythm / session |
|---|---|
| "8 times a day", "water", "every 2 hours" | times a day (spacing from "every N h") · tick |
| "at 9pm", "medication", "pill" | set time, important suggested for medication |
| "when the weather is good", "when it's sunny" | whenever + adds the "Dry evening" moment |
| "3 to 5 times a week", "3–5" | sessions/week with stretch |
| "most nights", "most days" | most days |
| "every day", "daily" | every day |
| "routine", "stretches", "intervals", "run/walk" | intervals (+ template) |
| "after the gym" | adds a moment with `.afterGoalCompleted` |
| "N minutes a week" / "N times a week" | a week |

The theme is inferred (same keyword table as `GlowTheme.infer`). Anything
unparsed falls back to "3 times a week, 20 min".

### 17.11 Implementation notes for the existing app

- The current `GoalEditorView` / `GoalEditorViewModel` / `GoalEditorModels` stay for v1. Build **`GoalEditorV2View`** under `Momentum/V2/`, opened from the v2 "+" buttons and from Goal detail → Edit (`ContentView+V2.swift` currently opens the old editor).
- **Rhythm → target storage:** until `TargetKind` is stored on `Goal`, keep it in the App Group JSON (like Moments), keyed by goal ID. Also write the nearest legacy fields (`unifiedDailyTarget`, `perDayTargets`, `targetPeriod`, `sessionCount`) so v1 screens, widgets and the watch still show something sensible.
- **Limits:** map "Only at home" to the existing location fields, weekday limits to `dayAvailability`, and time windows to `preferredTimesOfDay` where possible. Otherwise use JSON.
- **Moments:** use `MomentStore` (add the goal to `includedGoals`, or add to `excludedGoals` for a theme ✕).
- **Intervals:** `IntervalList` + `Interval`, with the two optional fields from §17.6.
- **Acceptance:** each scenario artboard is a test case. Creating it in the app must give the same sentence, "If you miss one" text, preview line and session summary.

---

## 18. Focus & capacity — managing many goals

**Prototype:** `Focus & Capacity.html` (+ `focus-capacity.jsx`). Sample data: 20
goals asking for ~18h a week against ~6h free. Artboards:
- the model card
- **Triage** (interactive)
- **Goals tab** grouped by state (interactive)
- **Sunday review · focus step** (interactive)
- **Today before / after**
- **Goal editor "This week"** section: new goal over capacity, the same switched to Focus, and an important goal

**Principle:** a soft focus set, sized by the real week. There's no hard cap.
Twenty goals all asking for attention make "Catch up" meaningless and turn
Today into a debt list.

### 18.1 Goal states

| State | Gets | Progress copy | Commits time? |
|---|---|---|---|
| **Focus** (≈3–5) | Catch up, nudges (within budget), ranking priority, "behind" judgement | "30 of 90 min" + bar | Yes — its full weekly target |
| **Ticking over** (default for the rest) | Offered on Today when a moment fits; ≈ 1 session a week expectation | Neutral: "40 min this week" / "Last: 9d ago" / "Ticking over · fits now" | **No** — uses spare moments |
| **Resting** | Hidden from Today, excluded from stats totals and insights; history kept | "Paused · last 31d ago" | No |
| **Always on** | Critical goals (`fixedTime(critical: true)`, §3.4) sit outside focus | "Daily at 21:00" | No (never counted) |

Ticking-over goals **never** show Catch up, **never** nudge, and never count as
missed. Opportunistic goals are ticking over by nature.

### 18.2 Capacity meter (component)

- "Your focus asks for **{load}** a week". The value is green when it fits, red when it's over. In triage before a focus exists, it reads "Your goals ask for…".
- **Bar:** filled to `load` and scaled to `max(load, free) × 1.1`. Green, turning into a red overrun past the `free` marker (a 2.5pt ink tick).
- **Caption:** "{x} spare for ticking over" or "{x} more than you had" · "▏~{free} free last week".
- **load** = Σ weekly target (minutes) of Focus goals. Count-per-day, set-time and opportunistic goals add 0.
- **free** = free time last week inside enabled moments, from EventKit gaps between 06:00–22:00. Use a 4-week median once there's history. Without calendar access, use the sum of moment windows, and label it "~{free} in your moments".

### 18.3 Triage (once, and from Goals any time)

**Triggered when** load-if-all-focus > 1.5 × free **and** there are ≥ 8 active goals, on the first v2 launch or after adding goals. It's also reachable from the Goals tab (meter → "Rebalance").

1. "**{n} goals. {k} are behind.**" · "That's not a willpower problem. Together they ask for more time than your week had." + the meter (all focus) + a legend of the three states. Buttons: **Suggest a focus** (sunset) / Not now.
2. "**This week's focus**":
   - The live meter at the top.
   - Groups Always on · Focus · Ticking over · Resting. Each row shows the goal and a one-line reason, with a state pill; tap the pill to cycle Focus → Ticking over → Resting.
   - An amber note "more than 5 rarely sticks" when Focus > 5.
   - CTA "Use this focus · {n} goals".
3. "**A week that fits.**" · "{n} focus goals lead Today. {m} tick over when a moment fits. {r} are resting — nothing lost." + meter + "Focus rotates in the Sunday review…". CTA **Go to Today**.

**Suggestion algorithm** (deterministic; MomentumKit `FocusPlanner`):
- critical → Always on
- `daysSinceLastSession ≥ 21` → Resting
- score the rest: `5·important + 1.5·behind + min(daysSinceLast, 14)/14`
- take the highest scores while `count < 4` and `load + target ≤ 0.8 × free` (skipping goals that don't fit)
- everything else → Ticking over

Reasons shown:
- "You marked it important"
- "Furthest behind"
- "No turn for {n} days"
- "No session in {n} days" (resting)
- "About 1 session a week, no pressure" (ticking over)

### 18.4 Goals tab (v2)

- The meter card under the Goals | Moments switch.
- Section cards in order:
  - **Always on**
  - **Focus · n** (+ "{load}/wk"): rows with a progress bar and Catch up
  - **Ticking over · n**
  - **Resting · n**: collapsed by default, rows at 55% opacity
- Each row has a state pill ("Focus ▾" is ink-filled; the others are outlined). It opens a sheet with three options, each showing **the resulting weekly load** ("4h/wk", red if it would be over).

### 18.5 Sunday review — focus step

The review becomes three steps: **1 · The week** (existing §6.9 header) → **2 · Next week's focus** → **3 · Targets** (Lower / Keep / Raise, only for focus goals).

Step 2:
- Sunset header "SUNDAY REVIEW · STEP 2 OF 3 / Next week's focus / Pick 3–5. Everything else ticks over."
- Live meter.
- **Rest suggestions** use the insight pattern (§6.12): "{goal} hasn't had a session in {n} days. Rest it for now?" · "It leaves Today and your numbers. One tap brings it back, history intact." Buttons **Rest it** / **Keep it ticking**. Shown for goals with 14–20 days without a session that aren't in focus.
- A checklist of candidates: current focus first, then by days since last session. Each row has a checkbox, tile, name, a reason ("Marked important", "0 of 60 min — behind", "No turn for 9 days") and the weekly target.
- The bottom CTA "Next: targets · {n} in focus", with an amber warning above it when > 5.
- **Rotation:** the pre-selected set is last week's focus minus any that hit their target 2 weeks running, plus the highest-scoring ticking-over goal.

### 18.6 Today rules

- Ranking: focus goals get a strong boost. Ticking-over goals compete only on moment strength (§11). Resting goals are excluded.
- **At most 2 "Catch up" badges on Today at once.** Pick the two most behind focus goals; the rest just show progress.
- Ticking-over rows read "Ticking over · fits now" (or the moment reason), never "behind".
- The footer counts them: "+ {n} more ticking over · {r} resting".

### 18.7 Goal editor — "This week" section (§17, new section ④; Extras becomes ⑤)

- **Segmented control:** Focus / Ticking over / Resting. Selected Focus is ink-filled.
- **Descriptions:**
  - Focus: "Catch-up, nudges and first place on Today."
  - Ticking over: "Shows up when a spare moment fits — about one session a week, no catch-up or nudges."
  - Resting: "Hidden from Today. History kept; bring it back any time."
- **Mini meter:** other focus load (grey), plus this goal (theme ink, or red if over), plus the free-time tick.
- **Copy:**
  - "This adds **1h** a week · focus totals **6h 30m** of ~6h 10m free."
  - Ticking over: "Commits no time — it uses spare moments. Your focus asks **5h 30m** of ~6h 10m free."
- **Over capacity + Focus:** an amber box: "That's **20 min** more than last week had. *Start it ticking over* or swap something out of focus in Goals."
- **Default for new goals:** Focus if it fits, otherwise **Ticking over** (the user can override).
- **Critical goals** show "**Always on.** Important goals sit outside focus and don't count toward your weekly load."

### 18.8 Notifications, stats, insights

- **Nudges:** focus goals only (plus critical goals). The §7 budget is unchanged.
- **Stats:** totals include focus + ticking over. Resting is excluded. The weekly review compares focus-goal completion.
- **Insights:** rest suggestions (above). "{goal} hit its target two weeks running — move it to ticking over?" frees a focus slot.

### 18.9 Model

See Models.swift: `FocusState`, `FocusPlanner`. Storage is App Group JSON
(`goalID → FocusState`, plus `focusChangedAt`) until it moves into SwiftData.
Add unit tests mirroring §18.3: 20 sample goals → Always on 1, Focus 4 with
load ≤ 0.8 × free, Resting = goals ≥ 21 days old.

---

## 19. Moment builder

**Prototype:** `Moment Builder.html` (+ `moment-builder.jsx`). It's also wired
into `Goal Editor v2.html`: tap **✦ New moment** under *When it shows up*.

Artboards:
- the idea card
- interactive from scratch
- time-of-day editing
- another-goal editing
- opened from the goal editor
- six built examples: Sunny mornings at home · After a run at home · While tidying the kitchen · Rainy evenings at home · Between meetings at home when drained · Before bed at home

**Goal:** low friction, delightful. Same language as the onboarding morph (§6.1):
the world changes as you build, so you can *see* what you're asking for. This
replaces the plain Form in `MomentEditorView.swift`. Keep that form as an
accessibility fallback, offered as "Edit as list" in the ⋯ menu.

### 19.1 Entry points

- Goal editor → *When it shows up* → **✦ New moment** chip, or the *Add to a moment* sheet → "+ New moment for {goal} ✦". The builder slides up full-screen with that goal pre-included. On save, the moment's name appears as a chip in the goal editor.
- Goals → Moments → **+** (empty) or tap a moment (edit).

### 19.2 Layout

1. **Scene** (top ~330pt, full-bleed under the status bar):
   - ✕ (top-left, on a white 75% disc) and a "NEW MOMENT" / "EDIT MOMENT" pill (top-right).
   - The status bar turns white on night skies.
   - The sheet below overlaps the scene by 18pt with 22pt top corners.
2. **Name**: 25pt, 800 weight, wraps to 2 lines. It's auto-generated (§19.5) and editable; editing shows a "✦ auto" pill to restore the generated name.
3. **Sentence**: "When [token] and [token] and [token]." **Tokens use the goal editor's sentence-builder style (§17.2):**
   - theme `tint` fill and theme `ink` text, 22pt, 800 weight, −0.4 tracking, 11pt radius, 3/10 padding;
   - the selected token is ink-filled with white text;
   - the connecting words ("When", "and", ".") are plain 22pt 800-weight ink;
   - an "or" inside a token is drawn at 55% opacity, 700 weight.

   The theme is the goal's (passed in from the goal editor), or a neutral Mindfulness tint from Moments. Tap a token to open its editor; a newly added token pops in.
   Under the sentence there's a dashed "**+ Or another way…**" chip (§19.8).
4. **Gut check** line (§19.6), with a coloured dot.
5. **Palette / editor tray** (`#EDEDF2`, 20 radius). It shows either the sticker grid or the editor for the selected condition:
   - **Stickers**: a 4 × 2 grid of slightly rotated tiles (−2…2°) that straighten on press, with an icon and label. Added ones turn ink. Footer: "All stickers must be true at once. Want an 'or'? Make a second moment."
   - **Editor**: icon, title, "…when {phrase}", **Remove** (red text) and **Done** (ink pill), then the options (§19.4).
6. **Offers these goals**: chips (✕ to remove) + "+ goals or whole themes" (dashed). Theme membership → "All Chores".
7. **Save**: sunset button "Save '{name}'" (truncated), disabled as "Add a sticker first". On save, a confetti burst from the scene centre and "✨ Moment saved", then dismiss.

### 19.3 The scene — how each sticker draws

| Sticker | Scene change | Notes |
|---|---|---|
| **Time of day** | Sky cross-fades to the daypart palette. The sun slides along a dotted arc (06:00 left → 22:00 right) to the window's midpoint, with a spring overshoot. | Night shows the moon + twinkling stars |
| **Weather** | Sunny: rotating rays + glow. Dry: drifting white clouds. Rainy: grey sky + slate clouds + falling rain. Cold: frosty tint + snow. Warm: "🌡 22°+" badge. | — |
| **Where** | A prop pops onto the hill: house (windows glow in the evening/night) · office tower · gym with a dumbbell sign · park trees + path. | — |
| **Another goal** | A floating card in the theme gradient with the goal glyph. *After*: a ring fills to ~70% plus "20 min today ✓". *During*: a pulsing red "now playing" dot. | Bobs gently |
| **Calendar** | A mini "TODAY" card. *Gap*: a dashed green slot "20+ min". *After meeting*: a grey block plus "meeting ends ↓". | — |
| **How I feel** | A speech bubble with a face (drained / okay / great). | Use SF Symbols / Genmoji-free art in the app |
| **Before bed** | Night sky + moon + a bed with a floating "z z". | Forces the night palette |
| **Focus mode** | A "☾ Work Focus" badge. | — |

**Sky palettes** (top → bottom):
- morning `#FFD3B8 → #FDEBDD`
- midday `#AFD6FF → #E5F1FF`
- afternoon `#C9DEF7 → #F5EADB`
- evening `#FFAE8A → #D8A2D8`
- night `#24285A → #5C4F92`
- none `#DCE7F4 → #F4F4F7`

Rain overlays `#8C9BB0 → #C3CCD8` at 75%. All transitions are 0.7s; props pop in
(`scale .3 → 1`, 0.55s, overshoot). **Tap any prop** to open its editor.
**Reduced motion:** no drift, rain, rotation or bobbing — just state cross-fades.

Build it in SwiftUI as a `ZStack` of layers driven by the condition list, using
`Canvas` / `TimelineView` for rain and stars and `matchedGeometryEffect`-free
springs for the sun position. No Lottie needed.

### 19.4 Condition editors

| Sticker | Options | Phrase in the sentence |
|---|---|---|
| Where | Home · Work · Gym · Out (uses saved places) | "at home" / "at work" / "at the gym" / "out and about" |
| Time of day | Daypart tiles (Morning 06–11, Lunchtime 11:30–14, Afternoon 14–17:30, Evening 17:30–21:30, Night 21–23:30) + a **two-handle sky slider** (05:00–24:00, 15-min steps; the track is the day's sky gradient) + Every day / Weekdays / Weekends | "in the morning" (exact daypart) or "07:15–09:30", + " on weekdays" / " at weekends" |
| Weather | Sunny · Dry · Rainy · Cold · Warm | "it's sunny" … |
| **Another goal** | Goal chips (theme coloured) + **While I'm doing it** / **After I've done…**. *After* adds an amount stepper + min / sessions + today / this week. | "while I'm tidying the kitchen" · "after 20 min of Morning run today" · "after 3 × Morning run this week" |
| Calendar | **A free gap** (+ minutes stepper) / **Right after a meeting** (10-min window) | "I have 20+ min free" / "right after a meeting" |
| How I feel | Drained · Okay · Great (from the session-complete mood) | "I'm drained" … |
| Before bed | minutes stepper (15–120) | "60 min before bed" |
| Focus mode | Work · Personal · Reading | "in Work Focus" |

One of each type per moment. Tapping an added sticker opens its editor rather
than adding a duplicate.

### 19.8 "Or" logic

- **Within a sticker: yes.** Place, Time of day, Weather, How I feel and Focus are **multi-select**. Picking several gives "or":
  - "at home **or** the gym"
  - "in the morning **or** evening" (scenario 2)
  - "it's sunny **or** dry"
  - "I'm drained **or** okay"
  - "in Work **or** Reading Focus"

  The editor hint says "Tap more than one for 'or'". The last selected option can't be removed; use **Remove** to drop the sticker. The scene shows a smaller second prop with an "or" tag, a ghost sun on the arc for each extra time window, and an "or dry" badge.
- **Across stickers: no.** Stickers always combine with **and**; mixing and/or in one sentence needs brackets and can't be drawn. "**+ Or another way…**" saves the current moment (with a small confetti burst) and resets the builder for the same goals, with the note "Saved 'X' — now another way to offer the same goals." From the goal editor, each saved way becomes its own chip.
- **Names and gut check:**
  - Names pluralise naturally: "Mornings & evenings at home", "Sunny or dry mornings at home or gym".
  - The frequency estimate sums the alternatives within a sticker (capped at 100%).
- **Model:** multi-select conditions carry sets or arrays — `place(Set<PlaceID>)`, `weather(Set<…>)`, `timeWindows([TimeWindow], days:)`, `mood(Set<…>)`, `focus(Set<…>)`. A condition holds if **any** of its values holds; a moment holds if **all** of its conditions hold. `Moment` gains no grouping. "Or another way" is just two `Moment`s with the same `includedGoals`.

### 19.5 Auto name

Lead with the most distinctive part, then add up to two qualifiers:
- If there's a time or weather condition, it leads: "{Weather adj} {daypart noun}". Adjectives: Sunny / Dry / Rainy / Chilly / Warm. Nouns: mornings / lunchtimes / afternoons / evenings / nights; "days" when there's weather but no time.
- Otherwise it leads with another goal ("While tidying the kitchen", "After a run"), then the calendar ("Free gaps", "Between meetings"), then "Before bed", the mood, or Focus.
- Qualifiers: place ("at home"), another goal, calendar, bedtime, mood ("when drained").

Examples:
- "Sunny mornings at home"
- "Rainy evenings at home"
- "After a run at home"
- "Between meetings at home when drained"
- "Before bed at home"

### 19.6 Gut check

"About **N×** last week · next likely **{Day ~HH:MM}**". Computed by **replaying
the last 7 days of signals** (location visits, weather history, calendar,
sessions, moods) against the conditions. The prototype fakes it with
multipliers. Wording:
- N < 1: amber dot, "Rare — less than once a week. Try fewer stickers."
- N > 10: blue dot, "Very often — about N× last week. Add a sticker to narrow it."
- Otherwise: green dot.

With no history yet (a new user), show "Momentum will learn how often this happens."

### 19.7 Model additions

Two new `MomentCondition` cases (MomentumKit `Moment.swift`):

```swift
case duringGoal(goalID: UUID)                    // while a session of that goal is running
case afterGoalProgress(goalID: UUID, amount: Int, unit: ProgressUnit /* .minutes | .sessions */, period: ProgressPeriod /* .today | .week */)
```

- `afterGoalCompleted(goalID:withinMinutes:)` stays, for scenario 8 ("after the gym").
- `MomentContext` gains `runningGoalID: UUID?` and `progress: [UUID: (minutesToday, sessionsToday, minutesWeek, sessionsWeek)]`.
- Add tests: "after 20 min of run today" is false at 15 min and true at 20; "while doing kitchen" is true only while that session runs.
- **During-goal moments** surface as a small "Pair with" suggestion inside Now playing for the running goal ("Spanish podcast fits while you tidy"), not as a nudge.

---

## 20. Completion toasts — the planner bar grows into them

**Prototype:** `Toasts.html` (+ `completion-toasts.jsx`). Artboards:
- the rules card
- an **interactive** demo over Today v3: tap a chip to fire any toast
- five looping storyboards: done · target reached · water tick · day done · day done (late)
- a gallery of every variant, with when it appears

**Principle:** quiet when a goal is done, warm when the day is. Like the Dynamic
Island, the toast **is the planner bar** expanding. There's no second floating
element, and nothing new covers Today.

### 20.1 The island

- **Collapsed** = the planner bar (§5): 50pt, glass, 25pt radius, at 92pt above the bottom. Chips + filter button.
- **Expand** on an event:
  - Height springs to fit the content (measured), over 0.55s with a slight overshoot (`cubic-bezier(.3,1.35,.5,1)`).
  - The insets go 14 → 10pt, so it grows a little wider. The radius goes 25 → 26, or 30 for Day done.
  - The planner chips drop 10pt and fade out (0.2s). The toast content fades in from 6pt above, after a 0.12s delay.
  - A theme-tint wash fades in from the left (`tint → clear` at 55%).
  - **Day done** cross-fades the whole island to the sunset gradient and adds a faint warm wash over Today.
- **Collapse:** the reverse. It returns to exactly the planner bar.
- **Gestures:** tap the island → goal detail (for Day done, the buttons act). Swipe down → collapse early. Press and hold → pause the timer.
- **Timer line:** 2pt, at the bottom inside the island, theme ink at 35%. It runs for the toast's duration. Day done has no timer line.
- **SwiftUI:** the planner bar's container holds `@State var island: IslandState?`. Animate the frame height with `.animation(.spring(response: 0.5, dampingFraction: 0.72))`. Cross-fade the two content layers with `.transition(.opacity.combined(with: .offset(y:)))`. Measure the toast with `.onGeometryChange`, or `fixedSize` in a `ZStack(alignment: .bottom)`. Use `.glassEffect` for the material.
- **No planner bar on the current screen** (Goals / Stats / Me tabs): use the same island as a free-floating capsule in the tab bar's bottom-accessory slot.

### 20.2 Content (one layout, many jobs)

[ring disc 40pt] [goal name 11pt soft · line 15.5pt 800 · sub 12pt soft · optional dots] [optional actions]

The ring disc is the theme gradient. Its ring sweeps to full (0.7s), then a ✓
pops in (overshoot). Variants without a ring just pop the ✓.

| Kind | Line / sub | Extras | Duration |
|---|---|---|---|
| **Done for today** | "Done for today" / "20 min · 40 of 60 this week" | Quick mood: 😮‍💨 🙂 🔥 → "Thanks — noted" (feeds `MoodStore`). Use SF Symbols in the app. | 6s |
| **Target reached (timer still running)** | "Today's 30 min — reached" / "Keep going or stop here" | **Keep going** · **Stop** (ink) | 8s |
| **Weekly target hit** | "60 of 60 this week ✓" / "Anything more is a bonus" | Sparkle burst after the tick. Replaces "done for today". | 5s |
| **Stretch extra** | "An extra — 4 of 3–5" / "Extras never count against you" | — | 4.5s |
| **Counter tick** | "3 of 8 today" / "Next around 14:10" | n dots, the newest popping · **Undo** | 4s |
| **Important goal** | "Taken at 21:04" / "Follow-up alert cancelled" | **Undo** | 5s |
| **Quick log** | "Logged 10 min" / "Done for today" | **Undo** | 5s |
| **Apple Health sync** | "Apple Health added 32 min" / "Done for today · 62 of 90 this week" | ♥ in the disc | 5s |
| **Paired apps lock** | "Locked again" / "Back with your next Chores session" | 🔒 in the disc | 3.5s |
| **Several at once** | "3 goals updated" / "From Apple Health and your widget" | Stacked discs | 5s |

**Day done** ("That's today done."):
- Eyebrow "THURSDAY · 18:20".
- Body "All 3 focus goals · 55 min. Everything else is ticking over — no pressure."
- Done-goal chips that rise in one by one.
- **Peek at tomorrow** (white) + **Nice** (translucent).
- Confetti from the island.
- **Late variant** (within the wind-down window, §6.15): "Wind-down starts at 22:00 — reading fits if you fancy it." The first button becomes **Start reading** (the top screen-free goal).

### 20.3 Rules

- **When it shows:** a completion happens while the app is in the foreground but **not** in Now playing (Now playing → Session complete handles that).
  - Triggers: the timer reaches its target on Today or the mini player, a ✓ tick, a quick log, Apple Health sync.
  - Completions that happened while away (widget, Live Activity buttons) arrive as **one summary** on the next open, after the recap banner (§6.2).
- **Day done:**
  - Fires when every **focus** goal (§18) that has something due today is satisfied, plus critical goals. Ticking-over and resting goals don't count.
  - **Once per day.** It waits for any goal toast to collapse, then expands from the bar.
  - Stays until it's tapped, with an 8s max if untouched.
- **Queue:** one at a time, max 3 queued. Same-goal events merge ("done" + "weekly" → weekly). ≥ 2 simultaneous completions → summary.
- **Haptics:** `.success` for done / weekly / day done. `.light` for ticks, relocks and Undo.
- **Reduce motion:** opacity-only expand and collapse. No ring sweep, sparkles or confetti.
- **Accessibility:** post `AccessibilityNotification.Announcement` with the full sentence ("Guitar practice done for today, 40 of 60 minutes this week"). Pause the timer while VoiceOver focus is inside. All actions are real buttons.
- **Copy:** lead with what happened, then neutral weekly numbers. Never guilt, streaks or "only X left". Ticking-over goals get the quiet version (sub = minutes only, no weekly progress).
- **Never a notification:** toasts are in-app only. The system notification policy (§7) is unchanged.
