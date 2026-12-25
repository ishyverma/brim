/** Where the page can take you, in the order it does. */
export const places = [
  { id: "menus", name: "Menus", group: "does", icon: "M4 6.500h16M4 12h10M4 17.500h7" },
  { id: "windows", name: "Windows", group: "does", icon: "M8 8V5h12v9h-4M4 8h12v11H4z" },
  {
    id: "focus",
    name: "Focus",
    group: "does",
    icon: "M20 14.500A8.500 8.500 0 0 1 9.500 4 8.500 8.500 0 1 0 20 14.500z",
  },
  {
    id: "world",
    name: "Clocks",
    group: "does",
    icon: "M12 3.500a8.500 8.500 0 1 0 0 17 8.500 8.500 0 0 0 0-17zM12 7.500V12l3 2",
  },
  { id: "clips", name: "Clips", group: "does", icon: "M9 4.500h6v3H9zM9 6H6v14h12V6h-3" },
  { id: "speed", name: "Speed", group: "why", icon: "M13 3.500L5.500 13.500H12L11 20.500l7.500-10H12z" },
] as const;

export type PlaceId = (typeof places)[number]["id"];

/** Every part of the page, so that it is always known which one is being read. */
export const sections = ["top", ...places.map((place) => place.id), "questions", "get"] as const;
