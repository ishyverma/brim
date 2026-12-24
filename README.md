# Brim

A row of floating islands in place of the Mac's Dock, in the colours of your wallpaper.

From left to right:

| Island | At rest | Click it |
|---|---|---|
| This Mac | memory and processor | graphs, network, storage |
| Status | weather, Wi-Fi, battery (and the time while a song plays) | Wi-Fi, dark mode, volume, brightness, lock |
| The pill | the time, a song, or a timer | your day, a shelf for files, settings. Pointing at it is enough |
| Apps | search, your apps, the Trash | opens, switches to, or hides an app. Right-click for more |
| Paintings | your wallpaper | twelve paintings to hang |

- **⇧⌘Space** searches apps and files, does sums, and understands "timer 10 min" or "Gym Fri 7am".
- **⌥Tab** shows every window. Type to narrow them down.
- Drop a file on the pill to keep it on the shelf, on an app to open it there, or on the Trash.
- Right-click any island but the apps to quit Brim or bring the Dock back.

## Your Dock

Brim turns on the Dock's own auto-hide with a very long delay, after writing down what the settings were. They go back when
you quit, and a small helper process puts them back if Brim crashes. By hand: `Support/restore-dock.sh`.

## Room for windows

macOS keeps space free only for its own Dock. With the Accessibility permission Brim shortens a window that would run under
the bar. Without it, and in full screen, the bar slides away and returns when the pointer touches the bottom edge.

## Build

Needs only Apple's command line tools.

    ./build.sh          # makes dist/Brim.app
    ./build.sh install  # copies it to /Applications and opens it
    ./test.sh           # tests the search engine

The app is signed ad hoc, so macOS may ask for permissions again after a rebuild.

## What goes online

The forecast (Open-Meteo), paintings (Wikimedia Commons), and lyrics (lrclib.net) only if you switch them on. File names stay in memory on this Mac.

## Looking at one state

    dist/Brim.app/Contents/MacOS/Brim --demo today     # also bar, shelf, settings, controls, vitals, paintings, search, switcher, song, drop, welcome
    dist/Brim.app/Contents/MacOS/Brim --demo check     # jumps about and checks every island ends up the right size
    dist/Brim.app/Contents/MacOS/Brim --demo tour      # times each move

Demos never touch the Dock.
