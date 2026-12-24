# Brim

A row of liquid islands in place of the Mac's Dock, in the colours of your wallpaper.

![The bar](pictures/bars.png)

![The day, in the corner](pictures/today.png)

![A card dripping out of its island](pictures/liquid.png)

## The islands

| Island | At rest | Click it |
|---|---|---|
| The pill | the time, or a timer that drains round its edge | your day: weather, timer, focus, shelf, to-dos, GitHub, calendar. Pointing at it is enough |
| Apps | search, your apps and folders, the Trash | opens or switches to an app |
| Status | weather, Wi-Fi, battery | Wi-Fi, dark mode, volume, brightness, lock |
| AI limits | how full Claude's and Codex's windows are | both limits, when they reset, when they run out at this pace |
| GitHub | today, and the last seven days | the year, your streaks. It needs only a name |
| Screen time | the day so far | which apps it went to, and the week |
| Localhost | the first dev server running | all of them, by project. Open or stop them |
| Colour picker | the last colour | pick from the screen; HEX, RGB, HSL, OKLCH or SwiftUI, and its contrast |
| Memory, Processor, Network, World clock, Next event | | |

Cards drip out of the bar and nothing else moves for them. The day opens in the right-hand corner; every other card hangs from its own
island.

### Where the AI figures come from

Brim reads the logs Claude Code and Codex keep on this Mac, and in them only token counts and limits. It needs no password and
sends nothing. Codex writes its limits down. Claude records a limit only when it is reached, so Brim compares the current five
hours with the fullest ones you have had. That is an estimate, and is marked ~.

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

**Stop Brim** in the menu bar quits it and brings the Dock back.

Brim turns on the Dock's own auto-hide with a very long delay, after writing down what the settings were. They go back when
you quit, and a small helper process puts them back if Brim crashes. By hand: `Support/restore-dock.sh`.

## Room for windows

macOS keeps space free only for its own Dock. With the Accessibility permission Brim shortens a window that would run under
the bar. Without it the bar slides away and returns when the pointer touches the edge. In full screen it is not there at all.

## Why it is smooth

The liquid is two filters the window server applies to the islands' bodies: a blur, then a sharp cut (`Goo.swift`). They are private to macOS;
if a version lacks them the islands are plain shapes. SwiftUI lays out what is inside an island once, at its final size. Everything that moves is a Core Animation layer on an
additive spring (`Glide` in `Motion.swift`), so the window server draws the frames and a movement can turn round halfway without a
jump. `--demo tour` ends by freezing Brim for 40 of every 50 ms while islands open and close.

## Build

Needs only Apple's command line tools.

    ./build.sh          # makes dist/Brim.app
    ./build.sh install  # copies it to /Applications and opens it
    ./test.sh           # tests the search engine

The app is signed without a certificate, under its own name, so its permissions survive a rebuild. The price is that another
unsigned program could claim the same name. Set `BRIM_IDENTITY` to a signing identity to close that gap.

The typeface is Figtree, under the SIL Open Font License (`Support/Figtree-OFL.txt`).

## What goes online

The forecast (Open-Meteo), and your public GitHub page if you give a name. File names stay in memory on this Mac.

## Looking at one state

    dist/Brim.app/Contents/MacOS/Brim --demo today     # also bar, tasks, shelf, settings, controls, vitals, github, world, search, switcher, drop, welcome
    dist/Brim.app/Contents/MacOS/Brim --demo check     # jumps about and checks every island ends up the right size
    dist/Brim.app/Contents/MacOS/Brim --demo tour      # times each move

Add `--top`, `--size large` or `--row memory,pill,apps`. Demos never touch the Dock or your settings.
