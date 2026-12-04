# koreader-smooth-scroll.patches

Unofficial user patch for [KOReader](https://github.com/koreader/koreader): smooth touch scrolling, like on a phone.

## What it does

- **Live scrolling:** in scrollable areas (KOReader's `ScrollableContainer`, for example the manga details window of the Rakuyomi plugin), the content follows your finger while you drag. Without the patch it only jumps when you lift the finger.
- **Inertia:** after a flick the content keeps gliding and slows down. Touching the screen stops it. It can be switched on and off with the checkbox "Inertial scrolling in lists and windows" at the bottom of the Settings tab (gear icon), in the file browser and in the reader (on by default; the entry is in English).
- **No accidental closing:** quick back-and-forth strokes ("multiswipe") over a scrollable area are swallowed, so windows that close on a multiswipe stay open.
- **Books on LCD screens:** on devices that are not E-Ink, the patch turns off KOReader's "low pan rate" so that scrolling a book in continuous mode updates 30 times per second instead of twice per second.

## Install

1. Copy `2-smooth-scroll.lua` to the `patches` folder inside your KOReader data folder (on Android: `/sdcard/koreader/patches/`). Create the folder if it does not exist.
2. Restart KOReader completely.

To remove it, delete the file and restart.

**Important:** the F-Droid build of KOReader (`org.koreader.launcher.fdroid`) turns user patches off on purpose, so this patch does nothing there. Use the build from the [KOReader releases](https://github.com/koreader/koreader/releases) or from koreader.rocks instead. It uses the same data folder, so your settings and plugins stay.

## Tested with

- KOReader v2026.07.1 (official Android build, arm64)
- TCL NXTPAPER 11 Plus (Android, LCD screen)

## Known limits

- Only `ScrollableContainer` is changed. Other widgets (lists and menus, `ScrollTextWidget`, the text viewer) still scroll as before.
- A swipe down that starts outside a scrollable area still reaches the window behind it. Windows like Rakuyomi's manga details close on it by design; the patch does not change that.
- Inside a book, KOReader's own inertia (Settings > Taps and gestures > Scrolling) is not touched by this patch. It uses only the last finger step, so tiny quick movements can glide far; switch it off there if that bothers you.
- Not tested on E-Ink devices.

## License

AGPL-3.0, the same license as KOReader. See [LICENSE](LICENSE).
