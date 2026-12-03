<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="SpaceGlance icon">
</p>

<h1 align="center">SpaceGlance</h1>

<p align="center">
  <b>See how much space is left on every disk — your Mac, external SSDs and your NAS — right on the desktop and in the menu bar.</b><br>
  Native WidgetKit widgets, live updates every few seconds, and a warning color before a disk fills up.
</p>

<p align="center">
  <a href="https://github.com/DenisVisualStudio/SpaceGlance/releases/latest"><img src="https://img.shields.io/github/v/release/DenisVisualStudio/SpaceGlance?label=download&color=0a84ff" alt="Download"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B-black" alt="macOS 14+">
  <img src="https://img.shields.io/badge/Swift-SwiftUI%20%2B%20WidgetKit-orange" alt="SwiftUI + WidgetKit">
  <img src="https://img.shields.io/badge/price-free-brightgreen" alt="Free">
  <a href="LICENSE"><img src="https://img.shields.io/github/license/DenisVisualStudio/SpaceGlance" alt="MIT License"></a>
</p>

<p align="center">
  English · <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="docs/images/hero-dark.png" alt="SpaceGlance widgets and menu bar, dark appearance">
</p>

## Why

If you shoot video, edit photos or keep a NAS, free space runs out quietly — usually in the middle of an import or an export. Finder only tells you when you go looking.

SpaceGlance keeps the numbers in view all the time: on the desktop as iPhone-style widgets, and in the menu bar as tiny bars or rings. A disk turns **orange** when less than 30 % is free and **red** under 20 %, whatever color you picked for it.

## Features

- **Desktop widgets** in small, medium, large and extra-large, each in three styles: **rings**, **bars** (a compact list, like Apple's own widgets) and **numbers**.
- **Every disk you use**: Macintosh HD, external drives (T7, SSD, SD cards…) and network shares (SMB / NAS). Pick which ones to show and their order.
- **Offline-friendly**: an unplugged drive or unreachable NAS shows *Not Connected* together with its last known numbers, instead of disappearing.
- **Live**: sampled every 5 seconds and on every mount / unmount / wake. Copy a few GB and the widget follows within seconds.
- **Menu bar module** with four styles — rings, compact bars, detailed bars (name + number + bar) and numbers — always with real numbers (`182.0G`, `3.1T`). Bar length and the brightness of the unused part are adjustable.
- **Your colors**: one theme color, or a different color per disk. Warning colors always win.
- **Light and dark** both designed, with an adjustable widget background.
- **Quiet**: no notifications, no alerts, no network access, no analytics, no account.
- **8 languages**: English, 简体中文, 繁體中文, 日本語, 한국어, Deutsch, Français, Español.
- **Free and open source** (MIT).

<p align="center">
  <img src="docs/images/menubar-dark.png" width="484" alt="The four menu bar styles">
</p>

## Install

1. Download `SpaceGlance.dmg` from the [latest release](https://github.com/DenisVisualStudio/SpaceGlance/releases/latest). It is signed with Developer ID and notarized by Apple.
2. Open it and drag **SpaceGlance** into Applications, then open it once. It starts at login from then on and lives in the menu bar.
3. Right-click the desktop › **Edit Widgets…**, search for **SpaceGlance** and add the size you like.

Or with [Homebrew](https://brew.sh):

```bash
brew tap DenisVisualStudio/tap && brew trust DenisVisualStudio/tap
brew install --cask spaceglance
```

Requires macOS 14 Sonoma or later.

> **Tip:** macOS dims desktop widgets to monochrome when the desktop isn't in focus. To keep the colors, set
> *System Settings › Desktop & Dock › Widgets › Dim widgets on desktop* to **Never**.

<p align="center">
  <img src="docs/images/hero-light.png" alt="SpaceGlance widgets and menu bar, light appearance">
</p>

## How it works

- **Why a host app?** Widget extensions are sandboxed and can't read `/Volumes`. A small menu bar app reads the capacities (`URLResourceValues`, with `statfs` as a fallback) and writes them to an App Group container; the widget only reads that file.
- **Never hangs on a sleeping NAS**: mounts are listed with `getfsstat(MNT_NOWAIT)` (kernel cache only), and each capacity read has a 4-second timeout. A share that doesn't answer is shown as *Not Connected* with its last numbers.
- **Free space like Finder**: `volumeAvailableCapacityForImportantUsage` (includes purgeable space) where the volume supports it.
- **Gentle on WidgetKit's budget**: timelines are reloaded only when a displayed string actually changes.
- **Menu bar**: drawn as a colored bitmap under the status button's own appearance, so it stays readable on light and dark menu bars; it is redrawn only when its content changes.

## Build from source

```bash
brew install xcodegen
git clone https://github.com/DenisVisualStudio/SpaceGlance.git
cd SpaceGlance
python3 scripts/i18n/build_catalog.py
xcodegen generate
open SpaceGlance.xcodeproj
```

The widget shares data with the app through an App Group, so it has to be signed by a real Apple Developer team. Before building, replace the team ID `D53PZCN22U` with your own in `project.yml` (`DEVELOPMENT_TEAM`), in both `.entitlements` files and in `AppGroup.id` (`Shared/Model.swift`), and change `com.denis` to your own bundle ID prefix.

Useful launch arguments:

| Argument | What it does |
|---|---|
| `--render <folder>` | Render every style, size and appearance to PNG files |
| `--showcase <folder>` | Render the README images with sample data |
| `--background` | Start without opening the settings window |

## About

Made by an independent designer and photographer in Toronto who needed to keep an eye on a MacBook, a T7 SSD and a NAS during long imports. The code was written mostly with AI (Claude), then tested and polished on real hardware.

Issues and pull requests are welcome. If SpaceGlance helps you, a ⭐ helps other people find it.
