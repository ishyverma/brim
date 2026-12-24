# Brim

A native macOS app that lives in the notch: music, weather, timers, your day, a file shelf, quick controls,
search and a window switcher, all in the colours of your wallpaper. Swift, AppKit and SwiftUI, no dependencies.

## Build

    ./build.sh            # dist/Brim.app
    ./build.sh install    # also copies it to /Applications and opens it
    ./test.sh             # engine tests

Apple's command line tools are enough; Xcode is not needed. macOS 15 or later.

## Use

| Do this | Get this |
| --- | --- |
| Point at the notch | Today, Shelf, Controls, Paintings, Settings |
| ⇧⌘Space | Search: apps, files, `18% of 240`, `10 km in miles`, `timer 10 min tea`, `focus 25`, `todo …`, `Gym Fri 7am` |
| Hold ⌥, press Tab | Every window. Type a name, or press 1–9 |
| Drag a file to the notch | It waits on the shelf |
| Right-click the notch | Settings, Quit |

## How it is made

- `Sources/BrimCore`: the file index, matcher, calculator and phrase reader. No UI.
- `Sources/Brim`: the app. `Island.swift` decides what is showing and how big it is, `Panel.swift` is the one
  window and its pointer and keys, `Motion.swift` holds every animation.
- `Support/media.m`: now-playing. Since macOS 15.4 only Apple's own programs may read it, so this runs inside `/usr/bin/perl`.

It uses private macOS calls for now-playing, brightness, dark mode, locking and matching windows.
They can break in a macOS update, and rule out the Mac App Store.

## Permissions, all optional

- Accessibility: lets the switcher raise one exact window. Without it you get the app's last-used window.
- Screen Recording: live window previews.
- Calendar: your week, and adding events.
- Desktop, Documents, Downloads: asked for only when you switch on "Search my folders".

The build is signed only for this Mac, so macOS may ask again after a rebuild. Set `BRIM_IDENTITY` to a signing
identity to avoid that.

## What goes online

- Open-Meteo: a town's name, for the forecast. Until you set one, the town in your time zone.
- LRCLIB: title, artist, album and length of the song, only with lyrics switched on.
- Wikimedia Commons: the paintings, when you open that tab.
- Google: only when you pick "Search the web".

File names stay in memory on this Mac.

## Checking it

    dist/Brim.app/Contents/MacOS/Brim --demo today --wallpaper some.jpg   # any tab, or search, switcher, drop, welcome
    dist/Brim.app/Contents/MacOS/Brim --demo tour     # times every first frame
    dist/Brim.app/Contents/MacOS/Brim --demo check    # jumps about at random and checks the shape settles
    swift run -c release brim-bench                   # file search against Spotlight's index
