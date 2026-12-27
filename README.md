# Brim

A row of islands in place of the Mac's Dock, in a warm brown, the colour of your wallpaper, or glass.

![The bar](pictures/bars.png)

![The day, in the corner](pictures/today.jpg)

![An island opened into its card](pictures/opening.jpg)

## The islands

| Island | At rest | Click it |
|---|---|---|
| The pill | the time, or a timer that drains round its edge | your day: weather, timer, focus, shelf, to-dos, GitHub, calendar |
| Apps | search, your apps and folders, the Trash | opens or switches to an app |
| Status | weather, Wi-Fi, battery | Wi-Fi networks, Bluetooth devices, sound, dark mode, brightness, lock |
| Now playing | the cover and title, from any app or browser tab | play, skip, and drag through it |
| Focus | a moon, or the time left | rounds of 15, 25 or 50 minutes, breaks between them, and the week |
| Notes | a dot when there is something on it | one page that saves as you type |
| Devices | headphones, mouse and keyboard, and how full they are | connect and disconnect |
| AI limits | how full Claude's and Codex's windows are | both limits, when they reset, when they run out at this pace |
| GitHub | today, and the last seven days | the year, your streaks. It needs only a name |
| LeetCode | your days in a row. The flame is lit once you have handed something in today | the year, your longest run, and the problem of the day. It needs only a name |
| Contests | the next one, and how long until it starts | what is coming on LeetCode and Codeforces, soonest first. The pill reminds you 15 and 5 minutes before |
| Screen time | the day so far | which apps it went to, and the week |
| Localhost | the first dev server running | all of them, by project. Open or stop them |
| Colour picker | the last colour | pick from the screen; HEX, RGB, HSL, OKLCH or SwiftUI, and its contrast |
| Memory, Processor, Network, World clock, Next event | | |

An island does not open something beside it: it grows into its card where it stands, its neighbours make room, and it closes back into
the same place. The day opens in the right-hand corner.

### Where the AI figures come from

Brim reads the logs Claude Code and Codex keep on this Mac, and in them only token counts and limits. It needs no password and
sends nothing. Codex writes its limits down. Claude records a limit only when it is reached, so Brim compares the current five
hours with the fullest ones you have had. That is an estimate, and is marked ~.

## Beside the notch

The menu bar gives way to two small rows beside the notch. On the left are the menus of the app in front; on the right Bluetooth, sound, Wi-Fi,
battery and the time, and behind the little arrow the icons other apps keep in the menu bar. Click a word and its menu unrolls below
it, then move along the others, or press, drag and let go. Scroll over the speaker for the volume.

The other apps' icons open their menus the same way, under the icon. An icon that has no menu, only a window of its own, gets a
real click where it really is.

Brim reads the menus when an app comes forward and again when the pointer comes near, so a click only has to draw them. This needs the
Accessibility permission. Without it, or with more than one screen, the real menu bar stays. In full screen macOS shows its own.
The real menu bar is only made invisible, for as long as Brim runs. Settings, or a right-click on the strip, brings it back.

macOS gives the names of Wi-Fi networks only to apps that may know your location, so Brim asks for that when you open the list.

## Making it yours

- **Drag an island** along the bar to move it. Right-click one to remove it, add others, or change the bar's size or place.
- **Drag an app** to move it, or pull it off the bar to remove it. Drop an app or a folder on the bar to keep it there.
- Drop a file on an app to open it there, on the Trash to delete it, or on the pill to keep it on the shelf.
- **Rest on a running app** to see its windows (needs Screen Recording). Unread counts need no permission.

## Keys

- **⇧⌘Space** searches apps and files, does sums, and understands "timer 10 min" or "Gym Fri 7am".
- **⌥Tab** shows every window as a card. Tab, arrows or the mouse move along, 1 to 9 jump, letters narrow them down, ⌫ closes one.
  Pictures of windows need Screen Recording, and reaching one exact window needs Accessibility.
- **⌃⌥B** walks along the apps: arrows, or a letter, then Return.
- **⌃⌥M** opens the menus: arrows, then Return. Or type a command's name in search.
- **⌃⌥V** shows what you copied, once you turn that on in Settings. It is kept in memory only, and what password managers mark is left out.
- **⌃⌥ and an arrow** sends a window to half the screen, then a third, then two thirds. ⌃⌥Return fills it, ⌃⌥C centres. These start
  switched off if you already have Rectangle, Magnet, Moom or Loop.

### Small jobs in search

Return copies the answer: `uuid`, `now`, `1766600000`, `password 24`, `lorem 40`, `base64 text`, `unbase64 …`, `urlencode …`, `sha256 text`,
`snake Some Name` (also `camel`, `pascal`, `kebab`), `hex 255`, `#2E5AA8`, `ip`. `json` tidies the JSON you copied, `kill 3000` stops a dev
server, and `join` enters the call that is about to start.

## Your Dock

**Stop Brim**, under the small face at the top right, quits it and brings the Dock back.

macOS lets no app take the Dock away, so it stays, small and wholly behind the apps on the bar, with only the open apps on it and
its hopping icons off. It would still notice the pointer through the bar and name its apps, so Brim keeps the pointer from it
(`Hush` in `Under.swift`, with the Accessibility permission). Swipes between desktops still reach it. What the
settings were is written down first. They go back when you quit, and a small helper process puts them back if Brim crashes.
By hand: `Support/restore-dock.sh`. With the bar at the top, or a second screen, the Dock hides itself instead.

## Room for windows

macOS keeps space free for its Dock, and only the Dock can tell the apps that are open how much. That is why it stays under the
bar: windows stop above it by themselves, at once and in one movement, whether you use a shortcut, the green button or Fill. Brim
never moves a window to make room. The row sits a little to one side when that is what it takes for the apps to hide all of the
Dock, and moves along when an app opens. Nothing lies over the screen at rest. Only while an open card has pushed the apps aside do
the few points that come bare show the wallpaper. In full screen the bar is away until the pointer goes to the lower edge.

While Mission Control closes, macOS draws its own menu bar for a fifth of a second. For that long the wallpaper lies between it
and the strip (`Overview` and `bridge` in `Crown.swift`).

## Why it is smooth

An island is one plain shape in one plain colour (`BodyView` in `Bar.swift`), which costs the window server next to nothing. SwiftUI lays out what is inside an island once, at its final size. Everything that moves is a Core Animation layer on an
additive spring (`Glide` in `Motion.swift`), so the window server draws the frames and a movement can turn round halfway without a
jump. `--demo tour` ends by freezing Brim for 40 of every 50 ms while islands open and close.

## Build

Needs only Apple's command line tools.

    ./build.sh          # makes dist/Brim.app
    ./build.sh install  # copies it to /Applications and opens it
    ./test.sh           # tests the search engine

The app is signed without a certificate, under its own name, so its permissions survive a rebuild. The price is that another
unsigned program could claim the same name. Set `BRIM_IDENTITY` to a signing identity to close that gap.

## What it asks macOS for in private ways

Hiding the menu bar, fixing the bar to the screen while desktops slide past, the clear glass, and what is playing all use calls Apple does not document. macOS tells only its own
programs what is playing, so its own `perl` asks for Brim (`Support/nowplaying.m`). A macOS update can break any of these; each one
then falls away by itself and the rest goes on.

## What goes online

The forecast (Open-Meteo), your public GitHub and LeetCode pages if you give a name, and the lists of
coming contests from LeetCode and Codeforces. File names stay in memory on this Mac.

## Looking at one state

    dist/Brim.app/Contents/MacOS/Brim --demo today     # also bar, tasks, shelf, settings, controls, vitals, github, world, search, switcher, drop, welcome, music, focus, notes, wifi, bluetooth, sound, battery, strip
    dist/Brim.app/Contents/MacOS/Brim --demo check     # jumps about and checks every island ends up the right size
    dist/Brim.app/Contents/MacOS/Brim --demo tour      # times each move

Add `--top`, `--size large` or `--row memory,pill,apps`. Demos never touch the Dock or your settings.

## The launch film

The Dock turns 25 and retires. The film is made with code, from the character to the music, and records the real app:
how is in [launch/README.md](launch/README.md).

## Licence

Brim is under the MIT License (`LICENSE`). Its typeface is Figtree, under the SIL Open Font License (`Support/Figtree-OFL.txt`).
