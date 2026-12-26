# Brim's website

Brim is a row of islands, and its page shows them as they are: filmed, not drawn again. Around them there is nothing but a colour.

```sh
npm install
npm run dev      # http://localhost:3000
npm run build    # writes out/
npm start        # serves out/ on http://localhost:4173
npm run lint && npm run typecheck
```

Next.js, Tailwind CSS, shadcn/ui and Torph, exported as plain files.

## The colours

Every part of the page says what colour it is on, with `data-ground="#d9c3ac"`. `shared/ground.tsx` gives the page the colour of the
part in the middle of the screen, and CSS fades from one to the next. What lies on it casts one kind of shadow, `.lifted`.

## The opening

A wall of posters round the reader, tiny ahead and huge beside, running through one of Brim's islands (`src/components/opening`).

- `curve.ts` has the sums, and `tunnel-shader.ts` does them backwards for every point of the screen. It is one drawing, with no
  3D library. What lies beside the reader streaks outwards.
- `engine.ts` turns it. One spring does everything: a step, a throw and coming to rest. Between two steps nothing is drawn.
- The island is a window in the wall, not a copy beside it. The poster in it takes one place, and the next hangs right outside, so
  they pass through in the order of `things.ts`. CSS lays the island out (`.lens`), and the engine measures it.
- What it says is one number about each. `shared/morph.tsx` turns one into the next with Torph, which is fetched after the page.
- The posters are photographs of things that exist only as code: a tomato timer, a trophy, a keyboard that says `:3000`.
  `art/studio/things.js` builds them, and three.js with a path tracer lights them. `cd art && npm install && node posters.mjs`
  takes all twenty into `public/wall.webp`, and the first one, small, into `first.css`, which comes with the page.
  `node posters.mjs 3 7 --look` takes only those, quickly, into `art/studio/look.png`. The site itself needs none of it. The
  order has to agree with `things.ts`.

## The films

Brim is not drawn again for the website: it is filmed (`src/components/film`, `public/films`).

- `art/films.sh` opens the real app with the made-up data of its demos (`Sources/Brim/Film.swift`), on a stage that lies below the
  desktop, and films that one window. Nothing of anybody's screen is on them, and no pointer either: an island opens, and that is
  what there is to see. `art/films.sh day` takes only the one.
- Everything is drawn as large as the film needs, 3840 by 2160, and not enlarged. It runs three times slower than it does and is
  played three times faster, so not one frame is missed.
- `reel.tsx` picks the file: 4K in HEVC where a film is that large and the computer plays it without an effort, HD in H.264
  everywhere else, and tall ones on phones. Nothing is fetched before somebody comes near, and only what can be seen plays.
- One button stops them all. With reduced motion asked for they start stopped, and stay where they are.

## Scrolling

Each part has one movement of its own, and it goes back the way it came. Only the opening holds the page.

| Where                | What happens                                                                               |
| -------------------- | ------------------------------------------------------------------------------------------ |
| `opening/film.tsx`   | The island grows into a whole Mac; then one steps back, and it was the first of four cards |
| `film/tilt.tsx`      | Comes up lying on its back, and stands straight once all of it is there                    |
| `film/drift.tsx`     | Lies nearer than the words beside it, and goes by a little faster                          |
| `film/unroll.tsx`    | Is let down like a roll of paper, which gets thinner on the way                            |
| `shared/heading.tsx` | A title comes up line by line, once                                                        |

`lib/progress.ts` reads the scrolling and lets a critically damped spring follow it, because a wheel turns in jerks. It is written
straight to `transform`, `clip-path` and `opacity`. Of the four cards one moves at a time; the pointer over another gives it the turn.

## Getting about

`src/components/nav` is one island at the top, and on a phone a row of signs under the thumb.

- A menu is not something beside the bar: the island grows into it, and from one to the next its pages turn to the side the pointer goes.
- Everything that moves is a CSS transition, so it can change its mind halfway. From the keyboard nothing is animated.
- `places.ts` is the list of parts. Both bars and the light that shows where you are read it.
- The sheet at the end (`ending/sheet.tsx`) is held by two strips of washi.

## Keeping it light

- Scrolling is read by `lib/progress.ts` and written straight to the elements. Nothing is rendered for it.
- `lib/shaders.ts` lets the browser prepare a drawing beside the page.

## The rest

- `src/components/world` has the planet. `node art/land.mjs` writes its map, from Natural Earth.
- With reduced motion asked for, the tree is already grown and nothing travels.

The paintings are by Van Gogh, Hokusai, Bierstadt and Church. They and the map are in the public domain.
