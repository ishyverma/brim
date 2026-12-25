"use client";

import { useEffect, useState } from "react";
import { flushSync } from "react-dom";

import { Heading } from "@/components/shared/heading";
import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from "@/components/ui/accordion";
import { cn } from "@/lib/utils";

const questions = [
  {
    id: "q-dock",
    ask: "What happens to my Dock?",
    answer:
      "It stays where it is, out of sight under the islands, so windows still stop where they should. Brim writes down your Dock’s settings before it changes any. Quit Brim and they go back. If Brim ever crashes, a small helper does it instead.",
  },
  {
    id: "q-stop",
    ask: "Does anything keep running after I stop it?",
    answer:
      "No. Choose Stop Brim and it is gone within a few seconds. It starts with your Mac only if you ask it to.",
  },
  {
    id: "q-private",
    ask: "What leaves my Mac?",
    answer:
      "Brim asks Open-Meteo for your town’s forecast. If you add them, your GitHub and LeetCode names go to those two, and the contests island asks LeetCode and Codeforces what is coming. File names, screen time, AI usage and what you copy stay on your Mac. There is no account and nothing is counted.",
  },
  {
    id: "q-permissions",
    ask: "Which permissions does it ask for?",
    answer:
      "None to start. Accessibility lets Brim show an app’s menus beside the notch and bring one exact window forward. Screen Recording shows small pictures of your windows. Calendar fills in your day. Leave any of them off and the rest still works.",
  },
  {
    id: "q-looks",
    ask: "Can I change how it looks?",
    answer:
      "Drag an island to move it, and right-click one to remove it or add others. The islands can be brown, the colour of your wallpaper, clear glass or dark, in three sizes, at the bottom or the top.",
  },
  {
    id: "q-figures",
    ask: "Where do the AI figures come from?",
    answer:
      "From the logs Codex and Claude Code keep on your Mac, and only the token counts and limits in them. Claude records a limit only when you reach it, so that figure is an estimate and is marked with a ~.",
  },
] as const;

export function Questions() {
  const [open, setOpen] = useState<string>(questions[0].id);
  const [linked, setLinked] = useState(false);
  // A link to a question opens it, also when it was the last one followed and nothing in the address changes.
  useEffect(() => {
    const answer = (hash: string) => {
      const asked = questions.find((entry) => `#${entry.id}` === hash);
      // All at once and before the page sets off, or the answer that closes would move the place it is going to.
      if (asked)
        flushSync(() => {
          setLinked(true);
          setOpen(asked.id);
        });
    };
    const arrive = () => answer(window.location.hash);
    const follow = (event: MouseEvent) =>
      answer((event.target as Element | null)?.closest?.("a")?.getAttribute("href") ?? "");
    const first = requestAnimationFrame(arrive);
    window.addEventListener("hashchange", arrive);
    document.addEventListener("click", follow);
    return () => {
      cancelAnimationFrame(first);
      window.removeEventListener("hashchange", arrive);
      document.removeEventListener("click", follow);
    };
  }, []);
  return (
    <section id="questions" data-sand="#ab959b" className="py-28 md:py-40">
      <div className="wrap grid gap-10 lg:grid-cols-[1fr_1.5fr] lg:gap-16">
        <Heading title="Before you go." />
        <Accordion
          data-stone=""
          className={cn(
            "stone rounded-[32px] px-6 md:px-8",
            linked && "**:data-[slot=accordion-content]:animate-none!",
          )}
          type="single"
          collapsible
          value={open}
          onValueChange={(id) => {
            setLinked(false);
            setOpen(id);
          }}
        >
          {questions.map((entry) => (
            <AccordionItem key={entry.id} id={entry.id} value={entry.id} className="scroll-mt-24">
              <AccordionTrigger>{entry.ask}</AccordionTrigger>
              <AccordionContent className="text-white/80">{entry.answer}</AccordionContent>
            </AccordionItem>
          ))}
        </Accordion>
      </div>
    </section>
  );
}
