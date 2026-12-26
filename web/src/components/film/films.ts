type Film = {
  /** What there is to see, for whoever cannot. */
  about: string;
  ratio: number;
  /** The part that is kept where a film is wider or higher than its frame: 0 the left or upper end, 1 the other. */
  keep: readonly [number, number];
  /** How wide for its height the one for phones is. */
  tall: number;
};

const wide = 16 / 9;

/** Brim itself, filmed by art/films.sh. Nothing on them is drawn for the website. */
export const films = {
  day: {
    about:
      "The clock on the bar opens into a card with the weather, to-dos and today’s events, and closes again.",
    ratio: wide,
    keep: [1, 1],
    tall: 1080 / 2340,
  },
  focus: {
    about:
      "The moon on the bar opens. A round of 25 minutes is started, and the time left goes on in the bar.",
    ratio: wide,
    keep: [0.8, 1],
    tall: 1080 / 2340,
  },
  music: {
    about: "The song on the bar opens into its cover, a line to move along, and buttons to pause and skip.",
    ratio: wide,
    keep: [0.2, 1],
    tall: 1080 / 2340,
  },
  colours: {
    about:
      "The dropper on the bar opens. A colour can be copied as hex, RGB, HSL, OKLCH or SwiftUI, and the last ones are kept.",
    ratio: wide,
    keep: [0.9, 1],
    tall: 1080 / 2340,
  },
  menus: {
    about:
      "Beside the notch the File, Edit, Format and View menus open one after another, then the battery and the Wi-Fi networks.",
    ratio: wide,
    keep: [0.5, 0],
    tall: 1,
  },
  windows: {
    about: "Every open window is a card. Two letters are typed, and only the one they belong to is left.",
    ratio: wide,
    keep: [0.5, 1],
    tall: 1,
  },
  clips: {
    about: "The last things copied open as a list above the bar, and the arrow keys move along it.",
    ratio: wide,
    keep: [0.5, 1],
    tall: 1,
  },
  apps: {
    about: "A wave runs along the apps on the bar and back. Each one swells and says its name.",
    ratio: 2.4,
    keep: [0.5, 1],
    tall: 4 / 3,
  },
} as const satisfies Record<string, Film>;

export type FilmName = keyof typeof films;
