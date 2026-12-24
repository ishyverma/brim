# Brim

A row of floating islands in place of the Mac's Dock, in the colours of your wallpaper.

## The islands

| Island | At rest | Click it |
|---|---|---|
| Memory, Processor, Network | live figures | graphs, storage |
| Status | weather, Wi-Fi, battery (and the time while a song plays) | Wi-Fi, dark mode, volume, brightness, lock |
| The pill | the time, a song, or a timer | your day: music, timer, focus, shelf, to-dos, GitHub, calendar. Pointing at it is enough |
| Apps | search, your apps and folders, the Trash | opens, switches to, or hides an app |
| Wallpaper | your wallpaper | twelve paintings to hang |
| GitHub | today, and the last seven days | the year, your streaks. It needs only a name |
| World clock | the first city | four cities, and a slider to look ahead |
| Next event | what is next today | your day |

## Making it yours

- **Drag an island** along the bar to move it. Right-click one to remove it, add others, or change the bar's size or place.
- **Drag an app** to move it, or pull it off the bar to remove it. Drop an app or a folder on the bar to keep it there.
- Drop a file on an app to open it there, on the Trash to delete it, or on the pill to keep it on the shelf.
- **Rest on a running app** to see its windows (needs Screen Recording). Unread counts need no permission.

## Keys

- **⇧⌘Space** searches apps and files, does sums, and understands "timer 10 min" or "Gym Fri 7am".
- **⌥Tab** shows every window. Type to narrow them down.
- **⌃⌥D** walks along the apps: arrows, or a letter, then Return.

## Your Dock

Brim turns on the Dock's own auto-hide with a very long delay, after writing down what the settings were. They go back when
you quit, and a small helper process puts them back if Brim crashes. By hand: `Support/restore-dock.sh`.

## Room for windows

macOS keeps space free only for its own Dock. With the Accessibility permission Brim shortens a window that would run under
the bar. Without it the bar slides away and returns when the pointer touches the edge. In full screen it is not there at all.

## Why it is smooth

SwiftUI lays out what is inside an island once, at its final size. Everything that moves is a Core Animation layer on an
additive spring (`Glide` in `Motion.swift`), so the window server draws the frames and a movement can turn round halfway without a
jump. `--demo tour` ends by freezing Brim for 40 of every 50 ms while islands open and close.

## Build

Needs only Apple's command line tools.

    ./build.sh          # makes dist/Brim.app
    ./build.sh install  # copies it to /Applications and opens it
    ./test.sh           # tests the search engine

The app is signed ad hoc, so macOS may ask for permissions again after a rebuild.

## What goes online

The forecast (Open-Meteo), your public GitHub page if you give a name, paintings (Wikimedia Commons), and lyrics (lrclib.net) only if you switch them on. File names stay in memory on this Mac.

## Looking at one state

    dist/Brim.app/Contents/MacOS/Brim --demo today     # also bar, tasks, shelf, settings, controls, vitals, paintings, github, world, search, switcher, song, drop, welcome
    dist/Brim.app/Contents/MacOS/Brim --demo check     # jumps about and checks every island ends up the right size
    dist/Brim.app/Contents/MacOS/Brim --demo tour      # times each move

Add `--music`, `--top`, `--size large` or `--row memory,pill,apps`. Demos never touch the Dock or your settings.
