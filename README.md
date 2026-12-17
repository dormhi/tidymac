<p align="right"><b>English</b> · <a href="README.tr.md">Türkçe</a></p>

<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Tidymac icon">
</p>

<h1 align="center">Tidymac</h1>
<p align="center"><i>Formerly MultiMac.</i></p>

<p align="center">
  <b>A native, lightweight maintenance app for small Macs.</b><br>
  Quick clean from the menu bar, rule-based cache cleanup, a small on-device model that learns what you leave behind,
  a SpaceSniffer-style storage map and an honest memory manager — built for an 8 GB / 256 GB MacBook.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-15%2B-black?logo=apple" alt="macOS 15+">
  <img src="https://img.shields.io/badge/Apple%20Silicon-native-black" alt="Apple Silicon">
  <img src="https://img.shields.io/badge/SwiftUI-no%20Electron-orange?logo=swift&logoColor=white" alt="SwiftUI">
  <img src="https://img.shields.io/badge/RAM-~55%20MB-brightgreen" alt="~55 MB RAM">
  <img src="https://img.shields.io/badge/CPU-%3C1%25%20idle-brightgreen" alt="<1% CPU idle">
  <img src="https://img.shields.io/badge/Xcode-not%20required-blue" alt="Xcode not required">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue" alt="MIT license"></a>
</p>

<p align="center">
  <img src="docs/images/overview.png" width="820" alt="Tidymac Overview: health summary, RAM / swap / disk gauges, where the disk is going and cleanable space">
</p>

> [!NOTE]
> The interface is available in **English, Turkish and Russian**. These screenshots show the English UI in the light
> theme; the [Turkish README](README.tr.md) shows the Turkish UI in the dark theme.

---

## Contents

- [Why](#why)
- [Features](#features)
- [Screenshots](#screenshots)
- [Automation rules](#automation-rules)
- [Smart Cleanup: how it learns](#smart-cleanup-how-it-learns)
- [RAM: why there is no "RAM cleaner"](#ram-why-there-is-no-ram-cleaner)
- [Safety model](#safety-model)
- [Installation](#installation)
- [Opening an unsigned app (Gatekeeper)](#opening-an-unsigned-app-gatekeeper)
- [Permissions](#permissions)
- [Usage](#usage)
- [How it works](#how-it-works)
- [Performance](#performance)
- [Limitations](#limitations)
- [Building from source](#building-from-source)
- [Project structure](#project-structure)
- [Credits](#credits)
- [License](#license)

---

## Why

On an 8 GB RAM / 256 GB SSD Mac, swap is almost always full and the disk keeps filling up with build leftovers:
`node_modules`, `.next`, `.venv`, npm / pip / Homebrew caches, browser caches… macOS's own storage screen lumps most of
it into *System Data*, and most "cleaner" apps are heavy, Electron-based or promise a fake "RAM boost".

Tidymac is the opposite: a small native app that shows exactly where space and memory go, cleans **caches, never
system files**, and stays out of the way in the menu bar.

## Features

| | |
| --- | --- |
| ⚡ **Menu bar quick clean** | One click scans and deletes everything the automation rules allow. Live RAM / swap / disk tiles and the top memory-hungry apps with a quit button. Icon-only by default so it never hides behind the notch. |
| 📊 **Overview** | Health summary with reasons, big RAM / swap / disk gauges, *where is the disk going?* (Library, Applications, Projects, dev tools, Downloads…), cleanable space per category and preset, memory breakdown, biggest projects and running dev servers. **Every percentage is clickable** and opens the right screen, filtered. |
| 🧩 **On-device AI model** | A fine-tuned Qwen3.5-0.8B (LoRA, Q4_K_M, ~535 MB) ships inside the app and runs fully on your Mac with llama.cpp. It judges each path (what it is, whether it is personal, whether it can go) and says why. It runs in a short-lived helper process that exits 30 s after its last answer (~200 MB while working). A deterministic safety gate always has the last word: personal and system files are never "safe to delete", whatever the model says. |
| 💬 **Feedback on the model** | Every verdict has a feedback button; a yellow **!** marks the ones the model is unsure about. Say *not needed* or *important*: *keep* always wins, *can go* gets a re-check (is it in use, is its app installed, are there photos, videos or documents inside) and an answer that agrees or explains why not. Your decisions are remembered on the next scan. |
| 🧹 **Detailed cleanup** | App caches, developer caches, project build leftovers, Xcode, logs, downloads, large & old files, Trash. **Normal scan** or **AI scan** (the model reviews the 80 largest items and makes the first selection; the final say is yours). *Safe / Balanced / Aggressive / AI* presets, per-project view, search, size & age filters, sorting, expand an item to pick sub-folders, delete permanently or move to Trash. A centered **Cleaning…** card shows item-by-item progress and freed space, then the rescan. |
| 🗺️ **Storage map** | SpaceSniffer-style nested treemap of the whole disk, your home or any folder. Color-coded safety (system / caution / safe / yours) and a strong warning before deleting anything protected. The sealed **macOS system volume** (`/System`, `/usr`…) shows up as its own read-only block, and folders only root can read (`/private/var/db`…) can be measured with **Scan as Administrator** (one macOS password prompt, read-only). |
| 🧠 **Memory manager** | Apps grouped with their helper processes, 30-minute RAM & swap chart, protected apps, alerts for swap %, critical pressure and apps above a limit. A plain-language **swap insight** tells you whether swap is actually hurting and which long-running app to **restart** to get memory back. Every action button is labeled: *Restart*, *Quit*, *Force Quit*. Memory is shown in 1024-based units like Activity Monitor, so 8 GB of RAM reads *8 GB*. |
| 🛰️ **Dev server finder** | Every process listening on a TCP port with project folder, port (opens `localhost`), uptime and memory — find the `npm run dev` you forgot three days ago. |
| 🤖 **Automation** | Eight cache rules you can toggle one by one, a schedule, low-disk trigger, *what would be deleted?* preview, optional RAM relief that closes the apps you chose when memory stays tight, and **Smart mode**: hand cleanup to the learned model, which only cleans what it is very sure about. |
| ✨ **Smart Cleanup** | An on-device model (a logistic model plus a small neural network, trained on your own decisions) ranks what you used and then left behind: idle projects' `node_modules`, leftovers of apps you removed, old Playwright / Node / Python / Homebrew / device-support versions, AI models you tried once. Every suggestion says *why* and how confident it is. It learns from what you clean, what you hide and whether cleaned folders come back, and remembers your choices per app, project and folder. Caches that refill right away are flagged as not worth cleaning, and old-but-important files are never suggested. |
| 🗑️ **Uninstaller** | Removes an app *with all its data*: the app, Application Support, caches, preferences, sandbox and group containers, cookies and web data, saved state, logs and crash reports, launch agents / daemons and helper tools, in your Library and the system Library. Items matched only by name are shown but not preselected; system-wide items ask once for an administrator password. Also lists leftovers of apps you already deleted. Apple apps are never offered. **Full uninstall** also searches hidden places (macOS's per-user cache folders in `/var/folders`, `~/.config`, `~/.cache`, `/Users/Shared`, backup copies, other copies of the app, installers in Downloads) and the model reviews what it finds. *Select all* picks everything at once. |
| 🛡️ **Never touch list** | Right-click any item or whole project to exclude it forever. Respected by every scan, preset, the automation and the deletion engine itself. |
| 🌓 **Glass look: Light, Dark or System** | Frosted glass cards and a translucent sidebar over a soft purple, pink and teal background, with gradient buttons for the main actions. The background is drawn once and only scaled afterwards. Pick the theme in *Settings › Appearance and language*. The sidebar collapses into a slim framed icon rail instead of disappearing. |
| 🌐 **Turkish, English and Russian** | Follows your Mac's language (Turkish or Russian if macOS uses it, English otherwise) and can be switched in Settings at any time, no restart needed. |
| 🪶 **Tiny footprint, smooth scrolling** | Native SwiftUI, ~55 MB RAM, < 1 % CPU when idle. Pages scroll at the display's full refresh rate: no live blur behind cards, heavy scans run one at a time at background priority, hover effects pause while scrolling. No root, no privileged helper, no background daemon; the AI model loads only while it works. Builds without Xcode. |

## Screenshots

### Menu bar

<p align="center">
  <img src="docs/images/menubar.png" width="380" alt="Tidymac menu bar panel: RAM, swap and disk rings, Quick Clean button, memory advice and the top memory-hungry apps">
</p>

The menu bar icon turns into a warning when memory pressure is high. The panel shows RAM / swap / disk (each tile opens
the related screen), **Quick Clean** with the result of the last run, a plain-language memory tip and the apps using the
most memory with their share of RAM. When swap is churning or memory is squeezed, a compact insight card appears with a
one-click restart of the app that would free the most. Hover a row to quit the app; click it to open its details.

### Overview

The screenshot at the top. *Where is the disk going?* measures the main folders and shows each as a share of the disk;
*Cleanable space* shows what each preset would free. Click a row to jump to the storage map or cleanup list for exactly
that item.

### Detailed cleanup

<p align="center">
  <img src="docs/images/cleanup.png" width="820" alt="Detailed cleanup screen with category bar, presets, filters and categories">
</p>

| Label | Meaning |
| --- | --- |
| **Preset: Safe / Balanced / Aggressive** | *Safe*: only automation-eligible caches · *Balanced*: + Xcode data, installers, leftovers of projects untouched for 30+ days · *Aggressive*: + every `node_modules`, `.venv`, build output and Trash; never items in use, old downloads, large files or unknown data |
| **Categories / Projects** | Group by category, or by project (`node_modules + .next + dist`) |
| **Size · Age · Sort · Selected** | Size filter · age filter · sort · show selected only |
| **Delete: Delete permanently / Move to Trash** | Delete for good, or move to the Trash (recoverable) |
| **Auto** badge | Will also be cleaned by the automation |

### Storage map

<p align="center">
  <img src="docs/images/storage.png" width="820" alt="Storage map: nested treemap of the Projects folder with an inspector and size list">
</p>

Each block is a folder or file, sized by the space it takes; double-click to dive in, the breadcrumb goes back.
Colors: 🟩 *Safe to delete* (caches, `node_modules`…) · 🟦 *Your file* · 🟧 *Caution* (app data / settings) ·
🟥 *System / Protected*. The inspector shows the reason for the
color, Finder / delete actions and the folder's contents.

### Memory

<p align="center">
  <img src="docs/images/memory.png" width="820" alt="Memory screen: swap insight card with a restart button, breakdown, 30 minute chart, dev servers and app list">
</p>

The card at the top reads the situation in plain language:

| Card | When | What it suggests |
| --- | --- | --- |
| **Swap is churning** | More than ~0.75 GB moved in or out of swap in the last 5 minutes | Close or restart something now, this is what makes the Mac stutter |
| **Memory is tight** | Memory pressure is not normal | Restart the biggest app that has been open for 3+ hours |
| **Swap is calm** | Swap is in use but not moving | Nothing; idle pages on disk do not slow you down |

Every button says what it does, and the destructive ones are red. App buttons appear when you hover a row, which keeps the long process list light:

| Button | Where | What it does |
| --- | --- | --- |
| **Restart** | Apps | Quits the app gracefully, waits for it to exit, opens it again in the background. Its memory starts fresh and its swapped-out pages are dropped |
| **Quit** | Apps | Asks the app to quit, like ⌘Q. It can still ask to save documents |
| **Force Quit** | Apps | Kills the app and its helpers immediately (asks for confirmation; unsaved work is lost) |
| **Terminate** | Single helper process | Terminates just that process |
| **Stop** / **Force Stop** | Dev servers | Stops a server with `SIGTERM` / kills it with `SIGKILL` |

### Automation

<p align="center">
  <img src="docs/images/automation.png" width="820" alt="Automation screen: task cards with question-style rules, rule chips with sizes, Smart mode and collapsible sections">
</p>

The tab holds three jobs, each a card with one on/off switch and a plain question-and-answer rule:

- **Clean caches automatically**: *When?* (hourly … weekly, or no schedule) · *If the disk fills up?* (clean right away below 5–50 GB free) · *What?* (rule chips showing how much each would free; hover for details). The footer says when it runs next and what it did last; **What gets deleted?** lists exactly what would go, **Run now** runs it now.
- **Smart mode: let the model clean**: *How often?* (daily, every 3 days, weekly) · *How sure must it be?* (80 / 90 / 95 %). It cleans only items that can be recreated, where both the logistic model and the neural network clear the bar, and never personal file kinds, running apps or busy projects. It does nothing until the model has seen 10 of your decisions. **What gets deleted?** lists the items with their confidence.
- **Quit apps when memory is tight**: *When?* (pressure high / critical / swap above X %, for N minutes) · *Which apps?* (your list) · *Which of them?* (only those unused for N minutes). The footer shows whether the condition is met right now and who is next.

*Never touched*, *Advanced* (notifications, running apps, log age, cooldown) and *History* are folded away until you need them. All jobs are **off by default**.

### Uninstaller

<p align="center">
  <img src="docs/images/uninstall.png" width="820" alt="Uninstaller: installed apps with sizes on the left, everything that belongs to the selected app on the right">
</p>

- **Left:** installed apps (Apple's own and Tidymac itself are left out) with size and last use, sortable and
  searchable; below them, **leftovers of removed apps**: data folders whose app is no longer installed.
- **Right:** everything that belongs to the selected app, grouped: the app, app data, caches, preferences, sandbox
  containers, shared group data, web data and cookies, window state, logs and crash reports, launch agents / daemons,
  helper tools. Matches by bundle id are preselected. Folders matched only by the app's name (for example
  `~/Library/Application Support/Code`, `~/.vscode`) are shown with a *Name match* badge and left for you to tick, and
  nothing is offered when another installed app shares that name, developer group or vendor folder.
- **Remove:** the running app is quit first, launch agents are stopped, then everything goes to the Trash (or is deleted
  permanently). Items in `/Library` that need root are removed after one administrator password prompt. A final gate
  re-checks every path right before deletion.

### Smart Cleanup

<p align="center">
  <img src="docs/images/smart.png" width="820" alt="Smart Cleanup: model card with what it pays attention to, and suggestions with reasons and confidence bars">
</p>

- **Model card:** whether it is still on its starting knowledge or already learning, how many folders it watches, how
  many of your decisions it learned from, its size, and *what it pays attention to*: its strongest weights (indigo makes
  a suggestion more likely, orange less). *Reset learning* goes back to the starting weights.
- **Used, then left behind:** the suggestions. Each row has a reason line (*Project idle for 73 days*, *Its app is no
  longer installed*), a confidence bar, the size, and on hover **Don't suggest** and Finder. Homebrew and Ollama are
  removed with their own tools, so those rows offer **Copy command** (`brew cleanup`, `ollama rm …`) instead of a checkbox.
- **What filled up since the last cleanup:** independent of the model. After every cleanup (any screen, automatic
  ones included) folder sizes in your home folder (three levels deep) and Applications are saved in the background;
  this card compares them with today and lists the folders that grew by more than 50 MB, pointing at the most specific
  folder responsible, with how much free space you lost since. Each row opens the storage map or Finder.
- **Refills quickly · not worth cleaning:** caches that came back within days of the last cleanup.
- **Untouched but looks important:** old folders with documents, photos or code, kinds you never accept, and
  information only: apps unopened for 120+ days, iPhone backups and Mail attachments. Never suggested.

## Automation rules

All automatic behaviour lives in the **Otomasyon** tab, and every rule can be switched off:

| Rule | What it deletes |
| --- | --- |
| App caches | Third-party caches in `~/Library/Caches` (never Apple's) |
| Browser & Electron caches | Only `Cache`, `Code Cache`, `GPUCache`, `ShaderCache`, `Service Worker` caches and `Crashpad/completed` of Chrome, Brave, Edge, Arc, Vivaldi, VS Code, Slack, Discord… **History, cookies and passwords are never touched.** |
| Developer tool caches | eslint, prettier, vite, webpack, prisma, typescript, node-gyp, go-build, expo, Android build cache, kube, docker buildx… (~40 tools) |
| Package manager downloads | npm, yarn, pnpm, pip, uv, poetry, Homebrew, CocoaPods, Cargo, gem, composer |
| Project framework caches | `.next`, `.turbo`, `.parcel-cache`, `.svelte-kit`, `.pytest_cache`, `.mypy_cache` — skipped while any process runs inside the project |
| Xcode & simulator caches | DerivedData, CoreSimulator caches, SwiftUI previews — skipped while Xcode or Simulator runs |
| Old logs & crash reports | Files in `~/Library/Logs` older than N days (default 7) |
| Old saved window states | `~/Library/Saved Application State` older than 30 days |

- Schedule from hourly to weekly, plus *clean now when free space drops below X GB*.
- *Skip caches of running apps* (on by default).
- **Preview** lists exactly what would be deleted and how much, without deleting anything.

**Never deleted automatically:** system folders, Apple caches, app data and settings, browser history / cookies /
passwords, `node_modules`, `.venv`, Downloads, large files, Trash and your *Never touch* list.

## Smart Cleanup: how it learns

Two models, both trained only on your Mac with your own decisions. No Core ML, no download, no cloud.

- **Logistic regression:** about 15 weights plus one starting bias per kind of suggestion. It starts from hand-tuned
  weights, so it is sensible on day one, learns one small step per decision and writes the *why* line.
- **Neural network:** 29 inputs → 32 → 16 → 1. The inputs are the same features, the kind of suggestion and four memory
  inputs: how often you accept this kind, how often you accept things from the same app / project / folder, how much
  evidence there is for that group, and how full the disk is. Every decision is kept in an example archive (up to
  40,000, about 7 MB) and the network is retrained on all of it after each decision (well under a second). Its say in
  the final score grows with the number of examples, up to 75 %, and stays at zero until you have made decisions both ways.

| Part | What it is |
| --- | --- |
| Features | Days unchanged, days unopened (or *unknown*), size, growth this week, *grew fast then stopped*, *refilled after cleaning*, app removed / app running, project idle / project busy, a newer version exists, can be downloaded again, you cleaned it before |
| Starting point | Weights tuned by hand from the cleanup rules, so it gives sensible suggestions on day one |
| Learns from | Cleaning a suggestion (yes) · **Don't suggest** (no, and that path is muted) · a cleaned folder refilling within 7 days (no) · a cleaned folder not coming back for 30 days (yes) · what you delete in **Detailed Cleanup** (yes) and the **storage map** (yes, a bit weaker) · items a preset ticked that you unticked on purpose (a weak no) |
| Guard rails | Each update is small and pulled back toward the starting weights, so one click can't wreck it |
| Memory | Logistic model ~1 KB, network ~18 KB, example archive up to ~7 MB; size history (up to 45 samples per path) is a few tens of KB. Loaded only while analysing or learning |
| When it runs | When you open the tab (at most every 6 hours), after regular and quick cleanups, and once a day in the background via the automation check. No daemon |
| Explanations | The reason line comes from the features that pushed the score up the most |

New sources it looks at, beyond the regular cleanup scan:

- **Leftovers of removed apps:** reverse-DNS folders (`com.vendor.app`) in Application Support, Caches, HTTPStorages,
  WebKit, Logs and Saved Application State whose app is no longer installed and that have been untouched for 30+ days.
  Folders named after the app (`Spotify`) are skipped because they are ambiguous; `~/Library/Containers` is skipped
  because reading it triggers a macOS privacy prompt.
- **Old versions:** Playwright browsers with a newer revision, nvm Node and pyenv Python versions (the default / global
  one, versions pinned in your projects' `.nvmrc` / `.python-version` and pyenv versions with virtualenvs are kept),
  Xcode device support for older iOS versions, simulators whose runtime is gone, old Homebrew Cellar versions.
- **AI models:** Hugging Face models and datasets, LM Studio, Whisper, PyTorch Hub and Ollama models.
- **Information only:** apps unopened for 120+ days (from macOS's *last used* date), iPhone backups, Mail attachments
  (with Full Disk Access).

macOS's *last used* date is not always updated, so a missing value counts as *unknown*, never as *never used*. It takes
a week or two of history before *grew fast then stopped* and *refills quickly* have anything to work with.

## RAM: why there is no "RAM cleaner"

Commands like `purge` only drop the file cache that macOS frees on its own the moment an app needs memory; they need
root and make the system slower for a while, and tweaking virtual memory directly risks crashing the system.

The only safe way to actually free memory is to close apps you are not using. Tidymac makes that easy and, optionally,
automatic:

- **See it:** pressure, swap, a 30-minute chart, and apps grouped with all their helper processes.
- **Act on it:** restart, quit or force quit from the menu bar or the Memory tab; stop forgotten dev servers.
- **RAM relief (off by default):** when memory pressure (or swap) stays high for *N* minutes, gracefully quit the apps
  *you* listed that have been in the background for at least *M* minutes. Apps can still ask to save documents; the
  frontmost app and protected apps are never closed; every action is logged and can send a notification.

### Can swap be moved back into RAM?

Not from an app, and not safely. macOS pages swapped-out memory back in only when the owning process touches it again;
there is no public API to force it, and tricks like disabling the pager or allocating memory to provoke paging need
root and make things worse. Swap that sits still costs nothing but disk space.

What works: **restart the app that owns it.** Its swapped-out pages are thrown away and it comes back with a fresh,
smaller footprint. The swap insight card points to the best candidate (the biggest app open for 3+ hours), and
**Yeniden Başlat** does it in one click. A full macOS restart clears swap completely.

## Safety model

Tidymac errs on the side of not deleting:

1. **Allow-listed targets.** Automation only deletes known cache locations, and deletes their *contents*, not the
   folders apps expect to exist.
2. **In-use guard.** Caches of running apps, DerivedData while Xcode runs and `.next` while a dev server runs are skipped.
3. **Final gate in the deletion engine.** Only paths inside your home folder can be deleted; top-level folders
   (`~/Library`, `~/Documents`, …) can never be removed as a whole; *Never touch* paths are rechecked right before
   deletion, and a folder that contains an excluded path is not removed.
4. **Age limits** for logs and saved window states.
5. **Safety classifier** in the storage map marks system, app-data and personal paths before you can delete them.
6. **Smart Cleanup only suggests, unless you turn on Smart mode.** Its suggestions come only from paths the deletion
   engine's final gate allows, personal-looking folders are never suggested, and nothing is deleted until you confirm.
   Smart mode deletes only regenerable items both models are sure about, after at least 10 of your decisions; its own
   cleanups never count as your decisions, only their outcome (did it refill?) is learned.

## Installation

### Download (easiest)

1. Download `Tidymac-<version>.dmg` from the [latest release](https://github.com/dormhi/tidymac/releases/latest).
2. Open it and drag **Tidymac** onto **Applications**.
3. The first launch is blocked because the app is not notarised. Open *System Settings › Privacy & Security*, scroll
   down and click **Open Anyway** (see [Gatekeeper](#opening-an-unsigned-app-gatekeeper) below).

Requires macOS 15 Sequoia or later on Apple silicon. The download is about 535 MB because the AI model is inside the app.

### Requirements for building

- macOS 15 Sequoia or later, Apple silicon
- Xcode **Command Line Tools** (`xcode-select --install`). Xcode itself is **not** needed.

### Build and install

```bash
git clone https://github.com/dormhi/tidymac.git
cd tidymac
./scripts/build.sh --install
```

This compiles the app, copies it to `/Applications/Tidymac.app` and launches it. The main window opens and the icon
appears in the menu bar; keep it in the Dock with *right-click › Options › Keep in Dock*.

<p align="center"><img src="docs/images/dock-icon.jpg" width="110" alt="Tidymac icon in the Dock"></p>

## Opening an unsigned app (Gatekeeper)

Tidymac is ad-hoc signed and not notarised. When you build it yourself it opens normally. If you install it from the
release DMG, or copy a built `Tidymac.app` from another Mac, and macOS says it *can't be opened*:

1. *System Settings › Privacy & Security* → scroll down → **Open Anyway**, or
2. remove the quarantine flag:

```bash
xattr -dr com.apple.quarantine /Applications/Tidymac.app
```

## Permissions

- **Full Disk Access** (recommended) lets the storage map read the whole disk:
  *System Settings › Privacy & Security › Full Disk Access* → add `/Applications/Tidymac.app`, then relaunch.
- **Notifications** for automatic cleanup, memory alerts and RAM relief.
- macOS may ask once for access to Desktop, Documents, Downloads or other apps' data during a scan.

## Usage

| Where | What |
| --- | --- |
| `⌘1` … `⌘8` | Overview, Cleanup, Uninstaller, Storage, Memory, Automation, Smart Cleanup, Settings |
| `⌃⌘S` or the sidebar button | Collapse the sidebar to an icon rail and back |
| Menu bar › **Quick Clean** | Run the automation rules now |
| Overview | Click any percentage to open that item in the storage map or cleanup list |
| Cleanup | Pick a preset or tick items, then **Clean**. Right-click › *Never touch* |
| Uninstaller | Pick an app, review what was found, **Remove** · leftovers of deleted apps are listed under the apps |
| Storage | Choose *Entire Disk / Home Folder / Folder…*, scan, double-click blocks to dive in |
| Memory | *Restart* restarts an app, *Quit* quits, *Force Quit* force quits. Right-click an app › add to protected apps. *Stop* stops a dev server |
| Automation | Turn a job on, answer its questions, click chips to pick what gets cleaned. **What gets deleted?** previews, **Run now** runs |
| Smart Cleanup | Tick suggestions and **Clean selected**, or **Don't suggest** to teach it. **Analyze again** rescans |
| Settings | Project folders, stale-project threshold, large/old file thresholds, alerts, protected apps, menu bar style, launch at login |

## How it works

| Data | Source |
| --- | --- |
| Used memory, wired, compressed, cached | `host_statistics64` — same formula as Activity Monitor, shown in 1024-based units like Activity Monitor (disk sizes use 1000-based units like Finder) |
| Swap | `sysctl vm.swapusage` |
| Memory pressure | `sysctl kern.memorystatus_vm_pressure_level` |
| Per-app memory | `proc_pid_rusage` (`phys_footprint`); XPC helpers (e.g. WebKit tabs) are attributed to their owner with `responsibility_get_pid_responsible_for_pid` |
| Listening ports / dev servers | `proc_pidinfo` + `proc_pidfdinfo` (no `lsof`), working directory via `PROC_PIDVNODEPATHINFO` |
| Folder sizes | `fts(3)` with allocated size (`st_blocks`), hard links counted once |
| Disk free space | `URLResourceKey.volumeAvailableCapacity` |
| Last used date (Smart Cleanup) | Spotlight `kMDItemLastUsedDate`, falling back to the newest access / modification time of the files |

## Performance

| | |
| --- | --- |
| Memory | ~55 MB (`phys_footprint`) with the window open |
| CPU when idle | < 1 % (3-second updates) |
| Cleanup scan | ~7 s for caches and build leftovers, ~17 s including the large-file search |
| Storage map | ~630 k files scanned in ~17 s, kept as ~16 k nodes in memory |
| Smart Cleanup | ~60 candidates analysed in ~12 s; network retrained in < 0.3 s even on a full 40,000-example archive |

Small folders in the storage map are collapsed and rescanned on demand, views observe only the data they show, the
window's minimum-size computation is cut off so live updates don't re-layout the whole window, and long lists are lazy.

## Limitations

- Smart Cleanup needs a week or two of history before it can tell refilling caches from abandoned folders.
- Ad-hoc signed, not notarised; meant to be built locally.
- No root helper: system-wide caches (`/Library/Caches`, `/private/var`) are shown but never cleaned. Root-only folders
  are measured on request through the standard administrator prompt, read-only.
- Apple silicon and macOS 15+ only.
- Rebuilding with the default ad-hoc signature resets Full Disk Access; sign with a stable identity to avoid it (below).

## Building from source

```bash
./scripts/build.sh            # → build/app.noindex/Tidymac.app
./scripts/build.sh --install  # also copy to /Applications and launch
./scripts/make-dmg.sh         # installer image: build/Tidymac-<version>.dmg
DEBUG=1 ./scripts/build.sh    # faster, unoptimised build
SIGN_IDENTITY="Tidymac Local" ./scripts/build.sh --install   # keep permissions between builds
./scripts/make-icon.sh        # regenerate the icon (drawn in code)
```

`build.sh` compiles every file in `Sources/` with `swiftc` — no Xcode project, no SwiftPM — assembles the `.app` with
`Resources/Info.plist` and the icon, and signs it.

### Broken Command Line Tools?

Some CLT updates leave an old `usr/include/swift/module.modulemap` behind that clashes with the new `bridging.modulemap`
(`redefinition of module 'SwiftBridging'`) and also breaks SwiftPM. `build.sh` detects this and hides the stale file
with a VFS overlay, so no `sudo` is needed. Permanent fix:

```bash
sudo rm /Library/Developer/CommandLineTools/usr/include/swift/module.modulemap
```

### Debug flags

```bash
# Print memory, disk, processes, cleanup scan, presets, automation preview, dev servers and a storage scan.
# Deletes nothing.
/Applications/Tidymac.app/Contents/MacOS/Tidymac --selftest ~/Projects

# Print only the Smart Cleanup analysis: candidates, scores, sections and reasons. Deletes nothing.
/Applications/Tidymac.app/Contents/MacOS/Tidymac --selftest --smart

# Render every tab and the menu bar panel to PNG (used for the screenshots in this README).
/Applications/Tidymac.app/Contents/MacOS/Tidymac --snapshot /tmp/tidymac-shots

# Open the main window on a given tab (overview, cleanup, storage, memory, automation, smart, settings), e.g. for profiling with `sample`.
/Applications/Tidymac.app/Contents/MacOS/Tidymac --tab memory

# Scroll a page by itself for a few seconds and report frame timing (frames, fps, late frames, worst frame).
/Applications/Tidymac.app/Contents/MacOS/Tidymac --scrolltest overview
```

The README screenshots are taken with `TIDY_DEMO=1` and `-projectRoots '("~/Developer")'` pointing at a folder of
sample projects, so no real project or file names show up.

## Project structure

```
Sources/Tidymac/
├── App/        Entry point, AppState & navigation, --selftest / --snapshot
├── Core/       Memory, disk & process readers, dev server finder, alerts, RAM relief, overview data
├── Cleanup/    Models & automation rules, scanner, large-file finder, deletion engine & store
├── Uninstall/  App uninstaller: installed apps, data finder (bundle id, name, team, vendor), safe removal, leftovers
├── Storage/    fts(3) walker, disk scanner, system volume & administrator scan, safety classifier, treemap layout, storage store
├── Smart/      Smart Cleanup: features, logistic model & neural network, size history, detectors, analysis, smart automation
└── UI/         Menu bar panel, main window, Overview, Cleanup, Storage, Memory, Automation, Smart Cleanup, Settings, theme
Resources/      Info.plist, AppIcon.icns
scripts/        build.sh, make-dmg.sh, make-icon.sh / .swift, toolchain-fix (VFS overlay for broken CLT)
docs/images/    README images (English, light theme; tr/ holds the Turkish, dark theme set)
```

## Credits

- The automation's cache target lists, age limits and *caches, not system files* approach were informed by
  [Mole](https://github.com/tw93/Mole) by tw93 (MIT). No code was copied; Tidymac is an independent Swift implementation.
- Treemap layout: *Squarified Treemaps* — Bruls, Huijsing & van Wijk.
- The on-device language model is a fine-tuned version of [Qwen3.5-0.8B](https://huggingface.co/Qwen/Qwen3.5-0.8B)
  by Alibaba Cloud (Apache 2.0). It runs with [llama.cpp](https://github.com/ggml-org/llama.cpp) (MIT).

## License

The app's source code: [MIT](LICENSE).
The model file is not in this repository; it ships only inside the app. Its base model's license and the notices are in
[Resources/Licenses](Resources/Licenses).
