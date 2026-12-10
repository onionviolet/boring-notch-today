# Boring Notch Today (Weibao's fork)

A fork of [Boring Notch](https://github.com/TheBoredTeam/boring.notch), the macOS app that turns the MacBook notch into a music and widget panel. **This is a personal fork: I build and run it on my own Mac, and I don't publish signed releases.**

## What's different in my fork

I wanted my planning notes in the notch, plus a few things the stock app doesn't do. Upstream's README is below this block, untouched. Everything here is Swift/SwiftUI plus a few Python scripts.

- **Today tab.** A read-only list of today's deadlines and tasks, and it's the default tab. It shows a snapshot of my planning vault. It can't complete tasks, scan files or run anything. Rows expand for details, and the scroll position survives closing the notch.
- **Publishing, with no network.** The app only reads one JSON file. A validator (`scripts/boring-notch-today.py`) and a small stdio MCP server (`scripts/boring-notch-today-mcp.py`) let an AI agent write that file. The Refresh button just leaves a request note. It can't wake an idle agent, and the status line says so.
- **Closed-notch glance.** A compact Today preview beside the notch, with controls for label, width cap and how far ahead deadlines show. Named presets (study, quiet, media) apply a small set of display settings.
- **D-hall tab.** Today's W&L dining hall menu, with a week of lookahead, search, station filters and ranked picks. Picks get rarity tiers from the saved history: rare for the two-week rotation, epic for a new take on something common, and prismatic (a rainbow border that slowly cycles colors) when something I want shows up that the hall almost never serves. It keeps the last good menu if the fetch fails.
- **Keep awake.** An Amphetamine-style cup in the header. Click to toggle, right-click for durations. Optional lid-closed mode, including "stay awake while Claude or Codex is working", with a watchdog that turns sleep back on if the app dies or the battery hits 10%.
- **Haptics.** Notch cues go through the trackpad actuator, with a strength slider.
- **Battery and jank fixes.** Fewer idle wakeups (the waveform and camera only run when needed, Today schedules its next change instead of ticking), cheaper open and hover animations, and a few gesture and now-playing timing fixes borrowed from Atoll.
- **No stock updater.** Updates are off so a stock release can't overwrite the fork. I update with `python3 scripts/install-local-update.py`.

## What's next

More D-hall tricks (a marker for prismatic days coming up, a log of every dish I've seen), a menu bar view so Today and D-hall still work when the lid is closed on an external display, and maybe a standalone app if keeping up with upstream stops being worth it. Details in [docs/Roadmap.md](docs/Roadmap.md).

## Run my version

There's no download. Build it yourself (macOS 14 or later, Xcode):

```bash
git clone https://github.com/onionviolet/boring-notch-today.git
cd boring-notch-today
xcodebuild -project boringNotch.xcodeproj -scheme boringNotch -configuration Release -derivedDataPath work/DerivedData CODE_SIGNING_ALLOWED=NO build
```

Then publish a starting payload and open the app:

```bash
python3 scripts/boring-notch-today.py sample --output /tmp/today.json
python3 scripts/boring-notch-today.py publish --input /tmp/today.json
open work/DerivedData/Build/Products/Release/boringNotch.app
```

Add `--args --today-preview-window` to `open` to see Today in a normal window. Setup for the MCP server and keep-awake is in [docs/Today.md](docs/Today.md) and [docs/KeepAwake.md](docs/KeepAwake.md). Python tests: `python3 -m unittest -v tests/test_publisher.py tests/test_bridge.py`.

Agents working in this repo should start with [CLAUDE.md](CLAUDE.md) and [HANDOFF.md](HANDOFF.md).

Same license as upstream (GPL-3.0). Most of the code is still the Boring Notch team's, and the Atoll fixes are adapted from [Atoll](https://github.com/Ebullioscopic/Atoll).

---

<h1 align="center">
  <br>
  <a href="http://theboring.name"><img src="https://framerusercontent.com/images/RFK4vs0kn8pRMuOO58JeyoemXA.png?scale-down-to=256" alt="Boring Notch" width="150"></a>
  <br>
  Boring Notch
  <br>
</h1>


<p align="center">
  <a title="Crowdin" target="_blank" href="https://crowdin.com/project/boring-notch"><img src="https://badges.crowdin.net/boring-notch/localized.svg"></a>
  <img src="https://github.com/TheBoredTeam/boring.notch/actions/workflows/cicd.yml/badge.svg" alt="TheBoringNotch Build & Test" style="margin-right: 10px;" />
  <a href="https://discord.gg/c8JXA7qrPm">
    <img src="https://dcbadge.limes.pink/api/server/https://discord.gg/c8JXA7qrPm?style=flat" alt="Discord Badge" />
  </a>
  <a href="https://www.ko-fi.com/alexander5015">
    <img src="https://srv-cdn.himpfen.io/badges/kofi/kofi-flat.svg" alt="Ko-Fi" />
  </a>
</p>

<p align="center">
  <a href="https://trendshift.io/repositories/14815?utm_source=repository-badge&amp;utm_medium=badge&amp;utm_campaign=badge-repository-14815" target="_blank" rel="noopener noreferrer"><img src="https://trendshift.io/api/badge/repositories/14815" alt="TheBoredTeam%2Fboring.notch |    Trendshift" width="250" height="55"/></a>
</p>
<!--Welcome to **Boring.Notch**, the coolest way to make your MacBook's notch the star of the show! Forget about those boring status bars—our notch turns into a dynamic music control center, complete with a snazzy visualizer and all the music controls you need. It's like having a mini concert right at the top of your screen! -->

Say hello to **Boring Notch**, the coolest way to make your MacBook’s notch the star of the show! Say goodbye to boring status bars: with Boring Notch, your notch transforms into a dynamic music control center, complete with a vibrant visualizer and all the essential music controls you need. But that’s just the start! Boring Notch also offers calendar integration, a handy file shelf with sharing support, a complete MacOS OSD replacement and more!

<p align="center">
  <img src="https://github.com/user-attachments/assets/2d5f69c1-6e7b-4bc2-a6f1-bb9e27cf88a8" alt="Demo GIF" />
</p>

<!--https://github.com/user-attachments/assets/19b87973-4b3a-4853-b532-7e82d1d6b040-->
---
<!--## Table of Contents
- [Installation](#installation)
- [Usage](#usage)
- [Roadmap](#-roadmap)
- [Building from Source](#building-from-source)
- [Contributing](#-contributing)
- [Join our Discord Server](#join-our-discord-server)
- [Star History](#star-history)
- [Buy us a coffee!](#buy-us-a-coffee)
- [Acknowledgments](#-acknowledgments)-->

## Installation

**System Requirements:**
- macOS **14 Sonoma** or later
- Apple Silicon or Intel Mac

---

### Option 1: Download and Install Manually

<a href="https://github.com/TheBoredTeam/boring.notch/releases/latest/download/Boring%20Notch.dmg" target="_self"><img width="200" src="https://github.com/user-attachments/assets/e3179be1-8416-4b8a-b417-743e1ecc67d6" alt="Download for macOS" /></a>

1. Open the downloaded `Boring Notch.dmg` file.
2. Drag **Boring Notch** onto the **Applications** folder in the installer window.
3. Wait for the copy to finish.
4. Eject the Boring Notch disk image in Finder.
5. Open **Boring Notch** from your **Applications** folder.

The installed app stays available after you eject the disk image. Opening the app inside the installer does not install it.

> [!IMPORTANT]
> Release builds are not notarized with Apple (macOS will warn you that Boring Notch is from an unidentified developer on first launch). This is expected behavior.
>
> You'll need to bypass this before the app will open. You only need to do this once. Use one of the methods below.

---

#### Recommended: Terminal (Always Works)

This is the quickest and easiest method. It only requires a single command and works consistently for all users. System Settings can sometimes fail and won't work for non-admin users.

After moving Boring Notch to your Applications folder, run:

```bash
xattr -dr com.apple.quarantine "/Applications/Boring Notch.app"
```

Then open the app normally.

---

#### Alternative: System Settings

> [!NOTE]
> This method doesn't work for all users. If this doesn't work, use the Terminal method above.

1. Try to open the app — you'll see a security warning.
2. Click **OK** to dismiss it.
3. Open **System Settings** > **Privacy & Security**.
4. Scroll to the bottom and click **Open Anyway** next to the Boring Notch warning.
5. Confirm if prompted.

---

### Option 2: Install via Homebrew

You can also install using [Homebrew](https://brew.sh). The Homebrew installation automatically bypasses the macOS security warning described above.

```bash
brew install --cask TheBoredTeam/boring-notch/boring-notch
```

## Usage

- Launch the app, and voilà—your notch is now the coolest part of your screen.
- Hover over the notch to see it expand and reveal all its secrets.
- Use the controls to manage your music like a rockstar.
- Click the star in your menu bar to customize your notch to your heart's content.

## 📋 Roadmap
- [x] Playback live activity 🎧
- [x] Calendar integration 📆
- [x] Reminders integration ☑️
- [x] Mirror 📷
- [x] Charging indicator and current percentage 🔋
- [x] Customizable gesture control 👆🏻
- [x] Shelf functionality with AirDrop 📚
- [x] Notch sizing customization, finetuning on different display sizes 🖥️
- [x] System OSD replacements (volume, brightness, backlight) 🎚️💡⌨️
- [ ] Bluetooth Live Activity (connect/disconnect for bluetooth devices)
- [ ] Weather integration ⛅️
- [ ] Customizable Layout options 🛠️
- [ ] Lock Screen Widgets 🔒
- [ ] Extension system 🧩
- [ ] Notifications (under consideration) 🔔
<!-- - [ ] Clipboard history manager 📌 `Extension` -->
<!-- - [ ] Download indicator of different browsers (Safari, Chromium browsers, Firefox) 🌍 `Extension`-->
<!-- - [ ] Customizable function buttons 🎛️ -->
<!-- - [ ] App switcher 🪄 -->

<!-- ## 🧩 Extensions
> [!NOTE]
> We’re hard at work on some awesome extensions! Stay tuned, and we’ll keep you updated as soon as they’re released. -->

## Building from Source

### Prerequisites

- **macOS 15.6 or later**
- **Xcode 26 or later**

### Installation

1. **Clone the Repository**:
   ```bash
   git clone https://github.com/TheBoredTeam/boring.notch.git
   cd boring.notch
   ```

2. **Open the Project in Xcode**:
   ```bash
   open boringNotch.xcodeproj
   ```

3. **Build and Run**:
    - Click the "Run" button or press `Cmd + R`. Watch the magic unfold!

## 🤝 Contributing

We’re all about good vibes and awesome contributions! Read [CONTRIBUTING.md](CONTRIBUTING.md) to learn how you can join the fun!

## Join our Discord Server

<a href="https://discord.gg/GvYcYpAKTu" target="_blank"><img src="https://iili.io/28m3GHv.png" alt="Join The Boring Server!" style="height: 60px !important;width: 217px !important;" ></a>

## Star History
<!-- BROKEN: GitHub now restricts the stargazer API for privacy reasons
<a href="https://www.star-history.com/#TheBoredTeam/boring.notch&Timeline">
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline&theme=dark" />
   <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline" />
   <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=TheBoredTeam/boring.notch&type=Timeline" />
 </picture>
</a>
-->
 <picture>
   <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-dark.svg">
   <source media="(prefers-color-scheme: light)" srcset="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-light.svg">
   <img src="https://raw.githubusercontent.com/TheBoredTeam/org-star-chart-updater/main/projects/boring.notch/chart-light.svg" alt="TheBoredTeam/boring.notch GitHub star history">
 </picture>

## Support us on Ko-fi!
<!-- <a href="https://www.buymeacoffee.com/jfxh67wvfxq" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-red.png" alt="Buy Me A Coffee" style="height: 60px !important;width: 217px !important;" ></a> -->
<a href="https://www.ko-fi.com/alexander5015" target="_blank"><img src="https://github.com/user-attachments/assets//a76175ef-7e93-475a-8b67-4922ba5964c2" alt="Support us on Ko-fi" style="height: 70px !important;width: 346px !important;" ></a>

## 🎉 Acknowledgments

We would like to express our gratitude to the authors and maintainers of the open-source projects that made this possible.

## Notable Projects
- **[MediaRemoteAdapter](https://github.com/ungive/mediaremote-adapter)** –  An open-source project that allowed us to use the Now Playing source in macOS 15.4+
- **[NotchDrop](https://github.com/Lakr233/NotchDrop)** – An open-source project that has been instrumental in developing the first version of the "Shelf" feature in Boring Notch.

For a full list of licenses and attributions, please see the [Third-Party Licenses](./THIRD_PARTY_LICENSES) file.

### Icon credits: [@maxtron95](https://github.com/maxtron95)
### Website credits: [@himanshhhhuv](https://github.com/himanshhhhuv)

- **SwiftUI**: For making us look like coding wizards.
- **You**: For being awesome and checking out **boring.notch**!


## Today tab in this fork

This personal fork adds a compact, read-only Today tab supplied through a local, validated JSON payload. A narrow stdio MCP server lets an authorized AI publish snapshots, while a macOS directory watcher displays atomic changes promptly and retains 15-second fallback polling. It never reads or writes the planning vault, and it cannot mark tasks complete. See [Today integration](docs/Today.md) for setup, live-state semantics, privacy, rollback, and upstream-sync instructions.

See the [Atoll comparison](docs/Atoll-review.md) for existing feature overlap,
selective reliability fixes, and optional additions considered for this fork.

Stock upstream updates are disabled in this fork to preserve Today.
