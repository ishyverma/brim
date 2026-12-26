/** Brim in small, looking over the edge. Its eyes are holes, and the lids close over them (globals.css). */
export function Mark({ className }: { className?: string }) {
  return (
    <svg viewBox="0 0 26 21" aria-hidden="true" className={className}>
      <path
        fillRule="evenodd"
        d="M4 15.5V10C4 4.3 7.3 1 13 1s9 3.3 9 9v5.5zM8.4 9.2a1.6 2.7 0 1 0 3.2 0 1.6 2.7 0 1 0-3.2 0zm6 0a1.6 2.7 0 1 0 3.2 0 1.6 2.7 0 1 0-3.2 0z"
      />
      <path className="lid" d="M8 6.2h4v6H8z" />
      <path className="lid" d="M14 6.2h4v6h-4z" />
      <rect y="17.4" width="26" height="2.9" rx="1.45" />
    </svg>
  );
}
