# Rarity tiers, effects and a no-notch roadmap (proposal, 2026-12-09)

*Proposal by Claude, 2026-12-09. Weibao approved the §5 build slice, `docs/Roadmap.md` and the README block on 2026-12-09 ("build both"); the rest remains proposal. Weibao's request: improve the D-hall food showcase with rarities and effects ("prismatic and more"), consider tiers for other parts of the app, a roadmap for moving past the notch, and a roadmap in the README.*

Continues the codes in `DHall-ideas-2026-10-27.md` (F1 to F7, U1 to U6, O1 to O10, R1).

## 1. What the saved menus show

Evidence: `~/Library/Application Support/boring.notch/DHall/menu.json` on 2026-12-09 (38 saved days, Oct 27 to Dec 11, 106 meals, 852 distinct hot-line dishes) and the 9 starred favorites in UserDefaults.

| Code | Finding |
|---|---|
| F8 | **The hall runs a two-week rotation.** Popcorn Shrimp (10/30, 11/13, 12/4), Philly Cheesesteak (10/31, 11/14, 12/5), Chicken Wings (11/4, 11/18, 12/9) and Butter Garlic Shrimp (11/6, 11/20, 12/11) return every 14 operating days. Thanksgiving break (11/21 to 11/28) paused the cycle rather than shifting it. |
| F9 | **Frequency alone can't define rarity.** 756 of 852 hot dishes appear at under 5% of meals. A "rare under 15%" rule tags about half of each day's hot line (21 to 56 items a day). |
| F10 | **Global Kitchen runs multi-day themes.** Chashu Pork Belly 11/8 to 11/10, Beef Bulgogi 11/15 to 11/17. One sighting can span three days, so the count should be runs, not days. |
| F11 | **Watched words differ in how scarce they are.** Over 38 days, separate runs: shrimp 6, steak 5, salmon 4, wings 3. Prime rib, carne asada, brisket, beef tips, bulgogi and barbacoa each have 1. A new salmon dish is ordinary here; prime rib is not. |
| F12 | **Daily dishes look like one long run.** Hamburger is served almost daily, so a run-count rule alone would call it "seen once." One-off status also has to cap total days. |

### Corrections to the chat proposal of 2026-12-09

- "Rare under 15% of meals" would have lit up half the menu (F9).
- "Returning after 14 days" is just the rotation (F8), so it would fire on every rotation dish on schedule.
- The drop forecast (O3 in chat) does **not** need app-level refresh to work inside the tab. Lookahead days are already in the saved menus. Only a closed-notch peek needs it (U6, O10).

## 2. D-hall tier ladder (calibrated)

Two axes. **Desire**: starred (3) or watched word (2), as today. **Scarcity**: measured from saved history with the rules below. Only desired items get a tier above Key. Undesired scarcity shows in the tooltip only ("First time on record", "Every ~2 weeks · last Dec 4"), never as a glow, because F9 would light up half the list.

| Tier | Rule (desired items only) | Look |
|---|---|---|
| Common | Staple (on at least 60% of meals) | Dimmed (as now) |
| Key | On at least 15% of saved days, or history still warming up | Yellow (as now) |
| Rare | Two or more separate runs, under 15% of days: the rotation dishes | Blue border, static |
| Epic | One run of at most 4 days, but the watched word is common (F11): a new salmon dish | Violet border, one shimmer sweep |
| **Prismatic** | One run of at most 4 days, and either starred or the watched word itself has at most 2 runs: prime rib, carne asada, a starred dish seen once | Rainbow border, foil text, sparkle burst |

Rules:

- **Run** = dates of a normalized name, with gaps over 3 days starting a new run.
- **Normalized name**: lowercase, `w/` becomes `with`, punctuation stripped, spaces collapsed. A separate grouping key; `DHallStore.key()` stays unchanged so existing stars still match.
- **Warm-up**: no tier above Key until 28 saved days on or before the judged day (two rotations). With 21 days, the replay gave 8 prismatics in week 47, because second-cycle dishes still looked new.
- **Judged as of its own date**: each day is scored with menus up to that day plus its 7-day lookahead. A recorded Prime Rib day stays prismatic when you browse back.
- **Break reset (R4)**: after winter break, history is trimmed at 60 days (`historyDays`), so January may forget fall's rotation and everything wanted looks new. Fix: keep a small sightings ledger (normalized name to dates, 365 days) separate from the 2 MB menu cache. That ledger also seeds a Food Dex later (O13). Built 2026-12-10: `menu-sightings.json` beside the menu cache; saved menus win on the days they cover, other days stay until 365 days old. It starts from what the cache holds (38 days from Oct 27); nothing earlier was ever saved.

### Replay without hindsight

Each day scored with only menus dated up to that day plus 6, 28-day warm-up, all rules above:

Warm from Dec 1 (the 28th saved day). Desired items above Key:

| Days | Prismatic | Epic | Rare |
|---|---|---|---|
| Dec 1 to 6 | Prime Rib (Dec 3) | Grilled Coulotte Steak | Meat Lover's Pizza, Popcorn Shrimp, Philly Cheesesteak |
| Dec 7 to 11 (Dec 10 and 11 are lookahead) | none | Grilled Salmon, Mambo Sauce Chicken Wings, Baked Salmon w/Tomatoes & Olives (2 days) | Chicken Wings, Butter Garlic Shrimp, Yucca Fries |

One prismatic in 11 days, about 2 epics and 3 rares a week, and 3 of 11 days with nothing above Key. The sample is one warm rotation, so treat these rates as a first read. Boring days stay boring (R3): no quota forces a glow. If prismatic ends up more than twice a week after break, tighten the family gate to 1 run.

## 3. Effects catalog

**Decision, 2026-12-09 (Weibao):** keep effects low-key. Built: prismatic gets a rainbow border that keeps cycling (one turn every 6 s) and a soft glow that shifts hue with it, and the name is a static rainbow. Epic gets a violet border that breathes over 4 s. Rare gets a static blue border. These loop only while the D-hall view is on screen, and Reduce Motion freezes them. Particles, the sparkle burst and the shimmer sweep were tried and removed because the particles covered the text. The once-per-day reveal state was removed with them. The catalog below is kept as the option list.

Ranked by value for cost. Effects play **once per item per day**, the first time you see it, then hold a static look. The played state lives in the store (persisted set of `date|name`, trimmed to 14 days), because the lazy list and `.id(date/meal)` rebuild chips and would replay `onAppear`. Reduce Motion gets the static look only. Nothing loops (battery work, `Battery-efficiency-2026-10-14.md`).

| Code | Effect | Tier | Cost |
|---|---|---|---|
| E1 | Static tier border and tint on chips and strip | All | Tiny |
| E2 | Foil text: angular rainbow gradient as the text fill | Prismatic | Tiny |
| E3 | One-shot border rotation (gradient angle 0 to 360 in 1.6 s) | Prismatic | Small |
| E4 | One-shot shimmer sweep (a light band crossing the chip) | Epic | Small |
| E5 | Sparkle burst: 5 to 8 `sparkle` symbols scale and fade around the chip, keyframed | Prismatic | Small |
| E6 | Soft colored glow (shadow) | Epic, Prismatic | Tiny; the strip's horizontal scroll view needs inner padding or it clips |
| E7 | Reveal: a prismatic chip starts face-down as "?" and flips when the strip appears | Prismatic | Medium; fun once, may annoy daily |
| E8 | Tier glyph in the day picker (`✦` prismatic, `◆` epic) beside the ★ count | All | Tiny |
| E9 | Haptic tick through the fork's haptics path when a prismatic reveals | Prismatic | Small; opt-in only |
| E10 | Closed-notch peek with the prismatic color edge before the meal (O7) | Prismatic | Large; needs O10 and meal hours |

## 4. Data signals beyond the glow

| Code | Signal | Source |
|---|---|---|
| O11 | **Last call**: a desired item on today and yesterday, absent from saved tomorrow ("⏳ last day"). Fired for Beef Bulgogi 11/17 and Baked Salmon 12/10 in replay. | Saved menus |
| O12 | **Rotation cadence** in the tooltip: "Every ~2 weeks · last Nov 14". Optional "likely back ~Dec 18" once two intervals agree; must skip break gaps. | Saved menus, F8 |
| O13 | **Food Dex**: every dish seen, first-seen date, runs, tier, % of rotation collected. Needs the R4 ledger. Built 2026-12-10 with changes: Weibao added events (Midnight Breakfast) and prime-dish trends. Dropped "% collected" (no eating data, so it would only mean "seen"), trend arrows (weekly counts like 2,0,2,2,0,3,0 are noise), and the full 833-dish list (mostly sides). First-seen dates inside the record's first 28 days read "On record since Oct 27". Weeks with under 3 saved days show as no data, not zero. | Ledger |
| O14 | **Upcoming drop**: the day picker marks lookahead days holding a prismatic ("Thu ✦"). Works today without app refresh. | Saved menus |
| O15 | **Theme night badge** (F7): a day where Global Kitchen and two other stations share one cuisine. Detection is guesswork; defer. | Saved menus |

## 5. Build slice I'd pick

E1, E2, E3, E5, E6, E8, O11 and the tooltip half of O12, plus the tier rules in §2 (without the ledger). That gives the full ladder with the prismatic moment, using only saved data, in roughly `DHallStore.swift` and `DHallView.swift`.

Build notes:

- Keep tier logic as pure static functions in `DHallStore.swift`: `tests/DHallMenuTests.swift` compiles that file standalone with `swiftc`.
- Build the sightings index where staples are rebuilt (`menus.didSet`) and again in `init`, since `didSet` doesn't run there. Clear it whenever `scores` is cleared.
- Tests: pin F8 (Popcorn Shrimp = Rare), F11 (Prime Rib = Prismatic, Grilled Salmon = Epic), F12 (Hamburger never above Key), warm-up and last call.
- Visual check: `--dhall-preview-window`, stepping to Dec 3 for Prime Rib. Today (Dec 9) has no prismatic.
- Installed-app check stays owed. The working tree has unrelated uncommitted notch-window edits (`ContentView`, `BoringNotchSkyLightWindow`, `NotchWindowManager`, `BoringViewModel`) that an install would also ship.

Later: R4 ledger, then O13 Dex, O14 drop marker, E7 reveal and E9 haptic as opt-ins. E10 only after O10.

## 6. Tiers elsewhere in the app

A tier means something only where the app holds real scarcity or urgency data. Forcing it elsewhere is glow inflation.

| Code | Area | Fit | Proposal |
|---|---|---|---|
| T1 | Today tab | Partial | Today is a read-only projection; the vault owns priority (CLAUDE.md hard boundaries). The app may style only what the payload already says: due today, overdue, required. A shared `TierStyle` could give "due today" a gold edge and "overdue" a red one. It must not invent importance. |
| T2 | Opportunity Board items | Not in app | `fit`, `cliff` and `recur` never reach the notch by design (Today.md §Opportunity database). Tiers there belong in the vault board, not the app. |
| T3 | Music, Shelf, Keep awake | No | No scarcity signal. Skip. |
| T4 | Shared effect module | Yes | Put E1 to E6 in one `TierStyle` view modifier so D-hall and any T1 use stay consistent and share the Reduce Motion and one-shot rules. |

## 7. Roadmap past the notch

**Why it matters:** lid-closed keep-awake already puts the Mac in clamshell use. An external display has no notch, so Today and D-hall disappear exactly when the Mac is docked. Every current MacBook has a notch, so the trigger is your docking habit, not new hardware.

**Evidence the content is portable:** `--today-preview-window` and `--dhall-preview-window` already render both tabs in ordinary windows. Upstream's non-notch display support is unverified in this fork (external display is listed as never verified in CLAUDE.md).

| Stage | Code | Step | Done when |
|---|---|---|---|
| 0 | N0 | Measure: does the installed app show a usable panel on the external display in clamshell? | Native check recorded in `Customization.md` |
| 1 | N1 | Separate content from host: Today, D-hall and Keep awake views take no notch geometry (mostly true already) | Views render the same in the notch and the preview window |
| 2 | N2 | Menu bar item (O8): next Today item or today's top D-hall tier in the menu bar; click opens the same views in a popover | Works with the lid closed |
| 3 | N3 | Floating or hotkey panel on any display, same views | Optional; only if N2 is too small |
| 4 | N4 | Decide: keep the notch host, or stop rebasing on upstream and ship a small standalone app with the fork's tabs. Upstream merges are already the costliest upkeep (`Upstream-review-2026-12-01.md`). | A dated decision from Weibao |

Rejected for now: WidgetKit (the extension sandbox can't run the curl fetch, and widgets refresh on the system's schedule) and a web or phone app (ntfy already covers phone pushes).

## 8. README roadmap

`README.md` is in a casual first-person voice, and `docs/Customization.md` already calls itself the customization roadmap. One owner per roadmap: put the full list in a new `docs/Roadmap.md` (Customization's open items, §5, §7) and add a short **What's next** block to the README that links it. Draft for the README, not applied:

> **What's next.** Rarity tiers for D-hall picks (prismatic when something good and rare shows up), a menu bar view so Today and D-hall work with the lid closed on an external display, and maybe a standalone app if keeping up with upstream stops being worth it. Details in [docs/Roadmap.md](docs/Roadmap.md).
