<div align="center">

<img src="MacStats/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="112" alt="MacStats icon">

# MacStats

**Your Mac's pulse, in the menu bar.**

A free, simple system monitor for macOS, with Raycast widgets to match.

macOS 14+ · Swift & SwiftUI · Raycast extension included · MIT licensed

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/panel-dark.png">
  <img src="docs/panel-light.png" width="336" alt="The MacStats panel with a number and a line graph each for CPU, memory, network, disk, GPU and battery">
</picture>

</div>

Fans spinning up? Wi-Fi crawling? Glance up. MacStats keeps a small pulse and your CPU % in the menu bar. Click it and six vital signs drop down, each with a graph of the last two minutes.

There's no account, no subscription and nothing to configure.

## Vital signs

| | What you see |
|---|---|
| **CPU** | Current usage and load average |
| **Memory** | Memory used, counted the way Activity Monitor counts it |
| **Network** | Download and upload speed |
| **Disk** | Free space |
| **GPU** | Current usage, on Macs that report it |
| **Battery** | Charge and time remaining, on Macs that have one |

Uptime sits in the corner, for bragging rights. Activity Monitor is one click away when you need to find the culprit.

## Light on its feet

A system monitor shouldn't be the thing slowing down your system. MacStats samples every 2 seconds using about 0.7% of one core and 14 MB of memory (measured on the author's Mac). It draws the panel only while it's open, checks the disk once a minute, and reads the battery when macOS says something changed.

It's private too: the app makes no network requests, and your readings stay on your Mac.

## Raycast widgets

Live in [Raycast](https://www.raycast.com)? The bundled extension works on its own, without the menu bar app.

<div align="center">
  <img src="docs/raycast-widget.png" width="720" alt="The System Stats widget in Raycast, showing CPU, memory, free disk space and GPU with concentric rings">
  <br><br>
  <img src="raycast/metadata/macstats-1.png" width="720" alt="The System Stats command in Raycast, listing CPU, memory, network, disk, GPU and battery readings">
</div>

- **System Stats widget**: your numbers with concentric rings
- **System History widget**: ten-minute charts of CPU, memory, GPU and network
- **System Stats command**: a live list, with a copyable summary
- **System Stats in Menu Bar command**: CPU % in the menu bar, everything else in its menu

## Install

1. Download the zip from the [latest release](https://github.com/francisceril/macstats/releases/latest). It runs on Apple silicon and Intel Macs.
2. Unzip it and drag **MacStats** into your Applications folder.
3. Open it. macOS will block it the first time, because the app isn't notarized by Apple.
4. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway**. You only do this once per download.

If you'd rather not bypass that warning, [build it yourself](#build-from-source).

MacStats adds itself to your login items the first time it runs. To turn that off, go to **System Settings → General → Login Items**.

### Build from source

You need Xcode, but not an Apple Developer account.

```bash
git clone https://github.com/francisceril/macstats.git
cd macstats
xcodebuild -project MacStats.xcodeproj -scheme MacStats -configuration Release -derivedDataPath build/DerivedData build
cp -R build/DerivedData/Build/Products/Release/MacStats.app /Applications/
open /Applications/MacStats.app
```

### Add the Raycast extension

You need Raycast, Node.js and a [copy of this repository](#build-from-source). From the `macstats` folder:

```bash
cd raycast
npm install
npm run dev
```

This imports the extension into Raycast. It stays there after you stop the command.

## Uninstall

Quit MacStats from its panel, then drag it from Applications to the Trash.

## Find your way around

| Folder | What's inside |
|---|---|
| [`MacStats/`](MacStats) | The menu bar app. Readings come straight from macOS in [`SystemStats.swift`](MacStats/SystemStats.swift). |
| [`raycast/`](raycast) | The Raycast commands and widgets, in TypeScript |

Found a bug or have an idea? [Open an issue](https://github.com/francisceril/macstats/issues).

## License

[MIT](LICENSE). Free to use, change and share.
