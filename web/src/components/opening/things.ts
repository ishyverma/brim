/** What an island can hold, in the order the posters hang: `art/posters.html` draws them, and has to agree. */
export const things = [
  { value: 25, unit: "min", name: "of focus, then rest" },
  { value: 24, unit: "days", name: "in a row on LeetCode" },
  { value: 38, unit: "%", name: "through La mer" },
  { value: 14, unit: "h", name: "until the next contest" },
  { value: 18, unit: "°", name: "and clear until nine" },
  { value: 13, unit: "today", name: "on GitHub" },
  { value: 7, unit: "PM", name: "where Maya lives" },
  { value: 100, unit: "copies", name: "to go back to" },
  { value: 66, unit: "%", name: "of the AI limit left" },
  { value: 5, unit: "windows", name: "two letters away" },
  { value: 12, unit: "min", name: "until the tea is ready" },
  { value: 5, unit: "ways", name: "to copy a colour" },
  { value: 84, unit: "%", name: "of the battery left" },
  { value: 3, unit: "things", name: "on your day" },
  { value: 3000, unit: "", name: "is your open port" },
  { value: 40, unit: "%", name: "left in the headphones" },
  { value: 2, unit: "h", name: "on the screen today" },
  { value: 1, unit: "page", name: "of notes, always there" },
  { value: 61, unit: "%", name: "of the memory in use" },
  { value: 8, unit: "min", name: "until the review" },
] as const;

/** The picture they are all on: public/wall.webp. */
export const sheet = { across: 5, down: 4, width: 440, height: 628 } as const;
