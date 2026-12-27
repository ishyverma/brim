# The launch film

The Dock turns 25, blows out its candles and retires. Everything here is made with code: the character and the old Dock are drawn
with three.js in Chrome, the music is worked out note by note, and every scene of the app is a recording of the real one.

    ./film.sh                          # records the app, 4K, one scene after another (needs ./build.sh first)
    python3 sound.py work/sound.wav    # the music and every sound, in a few seconds
    ./render.sh                        # draws all 3,420 frames in eight parts, about 15 minutes
    ./finish.sh                        # joins them, adds the sound, and cuts the short version

To look before rendering:

    node make.mjs --stills 1.5,6.7,19.4        # single moments, side by side, in look.png
    node make.mjs --draft --out draft.mp4      # all of it, small, in under a minute

| | |
|---|---|
| `src/film.js` | what happens when: scenes, words, and what Brim does. 120 beats a minute, so a beat is half a second |
| `src/world.js` | Brim, the old Dock with its candles, and the edge they stand on |
| `src/stage.js` | the camera. It draws every frame up to 32 times, which is where soft shadows and motion blur come from |
| `src/type.js`, `src/move.js` | words, and how things move |
| `make.mjs` | opens Chrome, hands it the recordings and takes the frames |

It needs Chrome, ffmpeg, Python with numpy, scipy and Pillow, and `npm install` in `web/art`.

Reading a recording in 4K takes about a gigabyte of memory. No more than two are ever read at once, the slow cores do it, and
rendering stops by itself when the Mac begins to swap.
