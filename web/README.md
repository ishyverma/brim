# Brim's website

Brim is a row of islands, so its page is a place made of islands: a raked sand garden. The islands are the stones, and when one of
them opens, the sand is raked anew around it.

```sh
npm install
npm run dev      # http://localhost:3000
npm run build    # writes out/
npm start        # serves out/ on http://localhost:4173
npm run lint && npm run typecheck
```

Next.js, Tailwind CSS, shadcn/ui and Torph, exported as plain files.

## The garden

`src/components/garden` draws one picture below the whole page. Any element can be part of it:

| Attribute             | What it does                                                                               |
| --------------------- | ------------------------------------------------------------------------------------------ |
| `data-stone`          | The furrows run round it, whatever its shape is just now. A number says how far, in pixels |
| `data-calm`           | Ground left smooth, for words                                                              |
| `data-sand="#e4dac9"` | The colour of the sand from here on                                                        |
| `data-apart`          | What moves in here leaves the sand as it is, and is not looked at                          |

It draws only when something has moved. The sand arrives after the words, which are all in the HTML.

## The opening

A wall of posters round the reader, tiny ahead and huge beside, running through one of Brim's islands (`src/components/opening`).

- `curve.ts` has the sums, and `tunnel-shader.ts` does them backwards for every point of the screen. It is one drawing, with no
  3D library. What lies beside the reader streaks outwards.
- `engine.ts` turns it. One spring does everything: a step, a throw and coming to rest. Between two steps nothing is drawn.
- The island is a window in the wall, not a copy beside it. The poster in it takes one place, and the next hangs right outside, so
  they pass through in the order of `things.ts`. CSS lays the island out (`.lens`), and the engine measures it.
- What it says is one number about each. `shared/morph.tsx` turns one into the next with Torph, which is fetched after the page.
- `node art/posters.mjs` photographs `art/posters.html` into `public/wall.webp`. The two have to agree on the order.

## Getting about

`src/components/nav` is one island at the top, and on a phone a row of signs under the thumb.

- A menu is not something beside the bar: the island grows into it, and from one to the next its pages turn to the side the pointer goes.
- Everything that moves is a CSS transition, so it can change its mind halfway. From the keyboard nothing is animated.
- `places.ts` is the list of parts. Both bars and the light that shows where you are read it.
- The sheet at the end (`ending/sheet.tsx`) lies in the sand like a stone, held by two strips of washi.

## Keeping it light

- Scrolling is read by `lib/progress.ts` and written straight to the elements. Nothing is rendered for it.
- `lib/shaders.ts` lets the browser prepare both drawings beside the page.

## The rest

- `src/components/bar` is the bar. An island grows into its card, with the two springs the app uses (`--ease-open`, `--ease-close`).
- `src/components/world` has the planet. `node art/land.mjs` writes its map, from Natural Earth.
- With reduced motion asked for, the film is a still, the tree is already grown and nothing travels.

The paintings are by Van Gogh, Hokusai, Bierstadt and Church. They and the map are in the public domain.
