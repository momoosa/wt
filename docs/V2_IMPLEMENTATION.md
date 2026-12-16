# Momentum v2: implementation notes

- **Spec:** `docs/design_handoff_momentum_v2/README.md`. Start with §0, §13 and §16.
- **Visual reference:** open `docs/design_handoff_momentum_v2/prototype/Main.html` in a browser.

Everything is behind **Settings → Design → Momentum v2 design** (`@AppStorage("useV2Design")`). It's also in **Me** once v2 is on. With the toggle off, the app behaves exactly as before.

## What's built

### Shell (README §5)
- **Tab bar:** v2 shows Today · Goals · Stats · Me. Plan and Search fold away: the planner opens from the planner bar on Today.
- **New goal:** the sunset **+** in the Today header and the Goals tab opens the existing goal editor.

### Screens (`Momentum/V2/`)
| README | File | Notes |
|---|---|---|
| §6.1 Onboarding | `OnboardingV2View.swift` | Welcome rails → intro pager (one continuous `position`, hero card interpolated per page, satellite chips, phone morph with re-ranking goals) → 4 setup steps → creates the first goal. Shown when v2 is on, onboarding isn't done and there are no goals. Replay it from Me |
| §6.2 Morning recap | `RecapV2View.swift` | Full screen or banner, following `RecapPolicy` (MomentumKit) |
| §6.3 Today v3 | `TodayV3View.swift`, `DayStripView.swift`, `V2Ranking.swift` | Moment header (active moment name), day strip, hero, 2 compact cards, waiting rows (with "Waits for …"), done list, recap banner, planner bar |
| §6.4 Goal detail | `GoalDetailV2View.swift` | Glow card, CATCH UP / ON PACE, START SESSION, Add entry / Skip today / Edit goal, Momentum noticed, week bars, Waits for, intervals, paired apps. "All details" → classic `GoalSessionDetailView` |
| §6.5 Now playing | `NowPlayingV2View.swift` | Single ring, or intervals with the ring shrinking into the header plus a setlist |
| §6.6 Session complete | `SessionCompleteV2View.swift` | Mood row → `MoodStore` (feeds the mood condition and "drained → shorter first") |
| §6.7 Goals / Moments | `GoalsTabV2.swift`, `MomentEditorView.swift` | Segmented. Moment cards show theme membership chips; the editor handles conditions, whole themes, single goals and exclusions |
| §6.8–6.9 Stats + review | `StatsV2View.swift` | Portfolio chart 1W / 1M / 3M / 1Y, change vs the period before, Sunday review (Lower / Keep / Raise scales the goal's daily targets), Log |
| §6.10 Me | `MeV2View.swift` | Signals, notifications (budget, recap mode, 7-day stats), paired apps, wind-down, all settings, replay onboarding |
| §6.12 Insights | `InsightEngine` (Kit) + `InsightCardV2` | Time-of-day skew, ignored nudges, target out of reach. Accepting one creates a moment, lowers the target or pauses nudges |
| §6.13 Paired apps | `PairedAppsManager.swift` | `FamilyActivityPicker` per theme. One named `ManagedSettingsStore` per theme: unlocked during a session in that theme, re-locked on stop or after a pause grace of 1, 2 or 5 min |
| §6.15 Wind-down | `WindDownManager.swift` | Bedtime from HealthKit (median of 14 nights) or manual; window 30 / 45 / 60 / 90 min; apps rest until wake time; screen-free goals rank first; "5 more minutes" once a night |
| §7 Notifications | `V2NotificationGate.swift` + `NotificationPolicy` (Kit) | Gate inside `SmartNotificationScheduler.scheduleNotification`, v2 copy, ledger. Responses are recorded in the notification delegate |

### Model and logic (`InternalPackages/MomentumKit/Sources/MomentumKit/V2/`)
Pure, Foundation-only and unit-tested:
- `Moment.swift`: `Moment`, `MomentCondition` (place, time window, weather, free gap, after-meeting, WFH day, Focus, rings, mood, bedtime, after-goal), `MomentContext`, `MomentEvaluator`
- `GoalTargetKind.swift`: `TargetKind` (README §3.4) + `TargetEvaluator` (behind, extra, satisfied, missed-at-end-of-day, counter spacing, fixed-time urgency) + `GoalAbsorption`
- `NotificationPolicy.swift`: budget, spacing, gap, per-goal limit, back-off, quiet hours and Focus; `RecapPolicy`; `ReviewAdjustment`
- `InsightEngine.swift`

**Tests:** `MomentumKitTests/V2ScenarioTests.swift` covers all 11 scenarios from README §16 plus the policy, recap, review and insight rules.

### Storage
Moments, moods, the nudge ledger and v2 settings live as **JSON / UserDefaults in the App Group** (`V2Stores.swift`), not SwiftData. The schema is declared in five places (app, widget, watch, two intents), and a mismatch can drop data. Moving them into SwiftData later is a deliberate migration, not part of this branch.

A one-time **migration** (`MomentStore.migrateIfNeeded`) turns each smart `GoalTag`, plus per-goal weather and location triggers, into Moments. The old fields stay, so v1 keeps working. With nothing to migrate, it seeds 4 starter moments.

### Completion island (README §20)
`V2/CompletionIsland.swift`. `PlannerIsland` replaces `PlannerBar` in Today's bottom inset; with no toast it *is* the planner bar. `CompletionIsland.shared` queues up to 3 toasts, merges toasts for the same goal, holds them while Now playing is open, shows "That's today done" once a day (UserDefaults key `v2.dayDoneShownOn`), and handles haptics and the VoiceOver announcement. Sources:
- `TodayV3View.DoneToast` → `goalsFinished` (done / weekly / extra / critical / count / summary, plus day done; the late variant appears inside wind-down + 45 min). Ticking-over goals get the quiet line.
- `SessionTimerManager.onTargetReached` posts `.momentumTargetReached`; ContentView shows Keep going / Stop when Now playing is closed. Stop ends the session through `handleTimerToggle`.
- `PairedAppsManager.sessionDidChange` → "Locked again" when a session ends with apps unlocked.
- Tick goals with a count per day → count dots instead of the old text toast.
Swipe down dismisses; a long press holds the countdown; Reduce Motion means fades only and no confetti.

### Touched existing files
- `ContentView.swift`: v2 state, tab set under the flag, Now playing / session complete swap, recap and onboarding covers, hooks. `permissionsViewModel` is no longer `private`.
- `ContentView/NavigationState.swift`: `AppTab.me`.
- `SettingsView.swift`: Design toggle.
- `Main/MomentumApp.swift`: records the notification response and the launch source.
- `SmartNotificationScheduler.swift`: policy gate + v2 copy.
- `Momentum.xcodeproj/project.xcproj`: `V2` synchronized folder.

## Still to do

- **DeviceActivity monitor extension.** The source and steps are in `MomentumDeviceActivityMonitor/README.md`. It's needed to enforce wind-down, and to re-lock paired apps after a pause, while the app is closed.
- **Place signal.** Place conditions stay false until region monitoring feeds `MomentContext.place`. Weather, calendar, mood, bedtime and chained goals are live; Focus and rings aren't yet.
- **Goal editor v2.** Now designed: README §17 and `prototype/Goal Editor v2.html`. Build `GoalEditorV2View` (rhythm token → `TargetKind`, "If you miss one" line, moments + limits, intervals with mixed timer/counter steps and repeat groups). It needs `Interval.repsTarget` and `IntervalList.layoutData` (§17.6) and a stored `TargetKind`.
- **Focus & capacity.** Designed in README §18 and `prototype/Focus & Capacity.html`. It adds the three priority levels (now worded Priority / When there's time / Paused in the app), the capacity meter (focus load vs free time last week), triage when load ≫ free, the review focus step with "Rest it?", max 2 Catch up on Today, and the editor's "This week" section. Put `FocusPlanner` in MomentumKit with tests, and store the state in App Group JSON.
- **Moment builder.** Designed in README §19 and `prototype/Moment Builder.html`. It replaces the Form in `MomentEditorView.swift` (keep the Form as an "Edit as list" fallback) with a living scene, stickers, a sentence of tokens, an auto name and the "how often" check. It needs the new `MomentCondition` cases `duringGoal` and `afterGoalProgress`.
- **Completion toasts — follow-ups.** The island is built (see below). Undo is wired for ticks and added entries. Not wired yet: Health-sync (♥) and the "Today plan done" summary from the planner sheet; tap-to-open goal detail; and moving the remaining v2 `ShowToast` callers (goal packs, editor save) onto the island.
- **Widgets / Live Activities v2, full dark mode, mini player.** These aren't designed yet (README §13).
- **Paywall.** Built on StoreKit 2 in `SubscriptionManager.swift`. Before release: create `com.moosa.momentum.pro.monthly` and `com.moosa.momentum.pro.yearly` in App Store Connect, and add terms and privacy policy links to the paywall. `Momentum.storekit` is for testing from Xcode; its prices are placeholders. The RevenueCat packages are linked but unused.
- **Watch complication.** The code is there, but it needs its own widget extension target before it can appear on a watch face.
- **Sync.** Moments, moods and v2 settings live in the App Group only, not iCloud.

## Build

These files were written without a compiler: the Linux VM can't run Xcode. They were only syntax-checked. Build and test locally:

```sh
DEVELOPER_DIR="/Applications/Xcode 27.2.app/Contents/Developer" \
  xcodebuild build -project Momentum.xcodeproj -scheme "Momentum iOS" \
  -destination 'generic/platform=iOS Simulator' -configuration Debug

cd InternalPackages/MomentumKit && swift test --filter V2
```
