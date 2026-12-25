const signs: Record<string, { name: string; path: string }> = {
  "⌘": {
    name: "Command",
    path: "M9 9h6v6H9zM9 9H6.5A2.5 2.5 0 1 1 9 6.5zM15 9V6.5A2.5 2.5 0 1 1 17.5 9zM15 15h2.5a2.500 2.500 0 1 1-2.500 2.500zM9 15v2.500A2.500 2.500 0 1 1 6.500 15z",
  },
  "⌥": { name: "Option", path: "M3 6h5.500l7 12H21M14.500 6H21" },
  "⇧": { name: "Shift", path: "M12 4L4 12.500h4.500V19h7v-6.500H20z" },
  "⌃": { name: "Control", path: "M6 14l6-6 6 6" },
  "↩": { name: "Return", path: "M20 5v6a3 3 0 0 1-3 3H5M9 10l-4 4 4 4" },
  "←": { name: "Left arrow", path: "M20 12H4M10 6l-6 6 6 6" },
};

/**
 * Text with the signs of a Mac's keys in it, drawn. Few fonts have them, and a browser that has to look for one goes through every
 * font on the computer while the page waits.
 */
export function Signs({ children: text }: { children: string }) {
  return [...text].map((letter, n) => {
    const sign = signs[letter];
    if (!sign) return letter;
    return (
      <span key={n} className="inline-block whitespace-nowrap">
        <span className="sr-only">{sign.name} </span>
        <svg
          viewBox="0 0 24 24"
          aria-hidden="true"
          className="-mb-[0.14em] inline-block size-[1.05em] fill-none stroke-current stroke-2"
          strokeLinecap="round"
          strokeLinejoin="round"
        >
          <path d={sign.path} />
        </svg>
      </span>
    );
  });
}
