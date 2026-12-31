# Ember

[![Website](https://img.shields.io/badge/Website-yorben.me-08090d?style=flat-square&logo=safari)](https://yorben.me/ember/)
[![Homebrew](https://img.shields.io/badge/Homebrew-cask-FBB040?style=flat-square&logo=homebrew)](https://github.com/Yvsleyen00941/homebrew-tap)
[![Scoop](https://img.shields.io/badge/Scoop-bucket-6d9ee0?style=flat-square)](https://github.com/Yvsleyen00941/scoop-bucket)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg?style=flat-square)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-macOS%2014%2B%20·%20Windows%2010%2F11-lightgrey?style=flat-square)](https://yorben.me/ember/)
[![Windows](https://github.com/Yvsleyen00941/Ember/actions/workflows/windows.yml/badge.svg)](https://github.com/Yvsleyen00941/Ember/actions/workflows/windows.yml)

**Ember is a free, open-source app for Mac and Windows that shows which app is making your computer hot, or filling its
memory.** A short swell of light rises along the bottom of that app's own window, with a small label that says who it is.
Then it's gone.

![Ember in action: violet light rises along the bottom of a browser window, the label opens into a card, and Quit cools it down](docs/ember.gif)

This is version 0.1, the first public version.

## Install

**Mac** (Apple silicon, macOS 14 or later)

- **Download:** get `Ember-macOS-v0.1.0.zip` from [Releases](https://github.com/Yvsleyen00941/Ember/releases/latest),
  unzip it and move Ember to Applications.
- **Homebrew:** `brew install --cask Yvsleyen00941/tap/ember`

It isn't notarized, so macOS won't open it the first time. Go to System Settings → Privacy & Security and click Open
Anyway. Ember lives in the menu bar and has no Dock icon.

**Windows** (10 or 11)

- **Download:** get `Ember-Windows-v0.1.0.exe` from [Releases](https://github.com/Yvsleyen00941/Ember/releases/latest).
  It's one small file and there's nothing to install: put it where you want to keep it and open it.
- **Scoop:** `scoop bucket add yorben https://github.com/Yvsleyen00941/scoop-bucket`, then `scoop install yorben/ember`

It isn't signed, so SmartScreen may ask once: click More info → Run anyway. Ember lives near the clock.

## What it does

- **Heat.** When one app works your processor hard for a while, warm light rises in its window. A short burst doesn't count.
- **Memory.** When your computer runs short of memory, the same happens in violet, on the app that holds the most. A
  full memory alone is normal and stays unmentioned.
- **Click the label** for the whole story in plain words, and to quit the app or leave it alone for an hour. Quitting is
  always the polite kind, so the app can still ask you to save.
- **It stays out of your way.** Ember waits until you're not typing, shows up for a few seconds and leaves. Not over
  films, games or presentations, and not about the same app again and again.
- **The menu always has an answer:** which three apps use the most memory, and which the most power (on Windows: the
  most of your processor).

| Heat | Memory |
|---|---|
| ![Warm light along the bottom of a browser window, with the label "Browser 7.8 W"](docs/heat.webp) | ![Violet light along the bottom of a browser window, with the label "Browser 6.2 GB"](docs/memory.webp) |

| The card | Windows |
|---|---|
| ![The card: Browser, running hot, with a gauge, a sentence and the buttons Quit Browser and Not now](docs/card.webp) | ![The same on Windows: violet light and the card on a browser window](docs/windows.webp) |

| Dark mode | The first opening |
|---|---|
| ![Violet light on a dark browser window](docs/dark.webp) | ![The welcome window in light and dark](docs/welcome.webp) |

## Permissions and privacy

- **None.** No Accessibility, no Screen Recording, no administrator rights.
- Ember sees numbers and window positions, never what is in a window or what you type.
- It has no tracking and never goes online. See [PRIVACY.md](PRIVACY.md).

## How it works

Two native apps that share the idea and the look, not the code.

| | Mac | Windows |
|---|---|---|
| Made with | Swift, AppKit, SwiftUI, Metal | C#, WPF on .NET Framework 4.8, which is already part of Windows |
| Heat | the energy each process used, in watts (`proc_pid_rusage`), averaged over about a minute and a half | the share of the whole processor each program used, averaged the same way |
| Memory | speaks up when macOS itself reports memory pressure | speaks up when at least 90% of the memory is in use for a while |
| Whose is it? | helpers count with the app macOS holds responsible for them | helpers count with the app that started them |
| While nothing is wrong | looks every 5 seconds | looks every 5 seconds |

- **Ember doesn't read temperatures.** It shows which app does the work that makes heat. If your computer is hot from
  the sun or a blocked fan, Ember stays quiet.
- **The system itself** can be busy too, for example after an update. You can't quit that, so Ember only mentions it in
  the menu.
- **After you quit an app** Ember gives the memory half a minute to recover before it looks at the next one.

## Build it yourself

**Mac:** needs Xcode and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```sh
cd mac
xcodegen generate
xcodebuild -project Ember.xcodeproj -scheme Ember -configuration Release -derivedDataPath build/rel build
```

`mac/scripts/release.sh` runs the tests and makes the zip for a release.

**Windows:** needs the .NET SDK.

```sh
dotnet run --project windows/Ember.Tests
dotnet build windows/Ember -c Release
```

Every change to the Windows app is tried on a real Windows machine by [a workflow](.github/workflows/windows.yml): it
starts a made-up browser that is busy or big on purpose, and photographs what Ember does.

| Argument | Does |
|---|---|
| `--fast` | Seconds instead of a minute and a half, to try things |
| `--only=Name` | Looks at one app only |
| `--log` (Mac), `--log=file` (Windows) | Writes down what it measures |

## Not yet

- Notarisation for the Mac and a signature for Windows, so the first launch goes without a detour.
- Macs with an Intel chip: they don't count energy per app the same way.
- Windows has had less real-world use than the Mac: it's tested by machine, and I work on a Mac. Tell me what you see.

Something off, or an idea? [Open an issue](https://github.com/Yvsleyen00941/Ember/issues).

## More apps by Yorben

All free.

- **[Frostline](https://github.com/Yvsleyen00941/Frostline)**: Snow piles up on your windows and a little red plow clears it. Mac and Windows. [Website](https://yorben.me/frostline/)
- **[Selkie](https://github.com/Yvsleyen00941/Selkie)**: The edges of your trackpad as sliders for volume and brightness. [Website](https://yorben.me/selkie/)
- **[Veil](https://github.com/Yvsleyen00941/Veil)**: The whole screen freezes over, except the one or two apps you're working in. [Website](https://yorben.me/veil/)
- **[Hup](https://github.com/Yvsleyen00941/Hup)**: A study buddy who smashes your doomscroll tabs shut. Mac and Windows. [Website](https://yorben.me/hup/)
- **[Rime](https://github.com/Yvsleyen00941/Rime)**: PDF reader for Mac: only the page is left, the rest freezes over. [Website](https://yorben.me/rime/)
- **[Tape](https://github.com/Yvsleyen00941/Tape)**: Stock ticker in the empty corner beside the Dock. [Website](https://yorben.me/tape/)
- **[Needle](https://github.com/Yvsleyen00941/Needle)**: What's playing, in the empty corner beside the Dock. [Website](https://yorben.me/needle/)
- **[Cockpit](https://github.com/Yvsleyen00941/Cockpit)**: Your day on one screen, for Mac and Windows. [Website](https://yorben.me/cockpit/)

## License

[MIT](LICENSE). Made with the help of AI (Claude).
