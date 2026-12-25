const links = [
  { href: "#menus", label: "Menus" },
  { href: "#windows", label: "Windows" },
  { href: "#focus", label: "Focus" },
  { href: "#speed", label: "Speed" },
  { href: "#questions", label: "Questions" },
];

export function Header() {
  return (
    <header className="pointer-events-none fixed inset-x-0 top-0 z-50 flex justify-center p-3 md:p-4">
      <div className="stone pointer-events-auto flex h-12 items-center rounded-full p-1.5 shadow-[0_8px_24px_-10px_rgb(30_15_5/0.6)]">
        <a href="#top" className="flex h-9 press items-center gap-2.5 rounded-full px-3.5 font-bold">
          <svg viewBox="0 0 26 10" aria-hidden="true" className="h-2.5 w-6.5 fill-lamp">
            <circle cx="3" cy="5" r="2.6" />
            <rect x="8" y="0.5" width="10" height="9" rx="4.500" />
            <circle cx="23" cy="5" r="2.6" />
          </svg>
          Brim
        </a>
        <nav aria-label="Main" className="hidden md:block">
          <ul className="flex">
            {links.map((link) => (
              <li key={link.href}>
                <a
                  href={link.href}
                  className="flex h-9 items-center rounded-full px-3.5 text-[0.9375rem] font-medium text-white/85 hover:bg-white/10 hover:text-white"
                >
                  {link.label}
                </a>
              </li>
            ))}
          </ul>
        </nav>
        <a
          href="#get"
          className="ml-2 flex h-9 press items-center rounded-full bg-lamp px-4 text-[0.9375rem] font-bold text-bark-deep"
        >
          Get Brim
        </a>
      </div>
    </header>
  );
}
