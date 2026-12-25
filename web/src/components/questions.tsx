import { Heading } from "@/components/shared/heading";
import { Accordion, AccordionContent, AccordionItem, AccordionTrigger } from "@/components/ui/accordion";

const questions = [
  {
    ask: "What happens to my Dock?",
    answer:
      "It stays where it is, out of sight under the islands, so windows still stop where they should. Brim writes down your Dock’s settings before it changes any. Quit Brim and they go back. If Brim ever crashes, a small helper does it instead.",
  },
  {
    ask: "Does anything keep running after I stop it?",
    answer:
      "No. Choose Stop Brim and it is gone within a few seconds. It starts with your Mac only if you ask it to.",
  },
  {
    ask: "What leaves my Mac?",
    answer:
      "The forecast for your town goes to Open-Meteo, and your GitHub name to GitHub if you add it. File names, screen time, AI usage and what you copy stay on your Mac. There is no account and nothing is counted.",
  },
  {
    ask: "Which permissions does it ask for?",
    answer:
      "None to start. Accessibility lets Brim show an app’s menus beside the notch and bring one exact window forward. Screen Recording shows small pictures of your windows. Calendar fills in your day. Leave any of them off and the rest still works.",
  },
  {
    ask: "Can I change how it looks?",
    answer:
      "Drag an island to move it, and right-click one to remove it or add others. The islands can be brown, the colour of your wallpaper, clear glass or dark, in three sizes, at the bottom or the top.",
  },
  {
    ask: "Where do the AI figures come from?",
    answer:
      "From the logs Codex and Claude Code keep on your Mac, and only the token counts and limits in them. Claude records a limit only when you reach it, so that figure is an estimate and is marked with a ~.",
  },
] as const;

export function Questions() {
  return (
    <section id="questions" data-sand="#ab959b" className="py-28 md:py-40">
      <div className="wrap grid gap-10 lg:grid-cols-[1fr_1.5fr] lg:gap-16">
        <Heading title="Before you go." />
        <Accordion
          data-stone=""
          className="stone rounded-[32px] px-6 md:px-8"
          type="single"
          collapsible
          defaultValue={questions[0].ask}
        >
          {questions.map((entry) => (
            <AccordionItem key={entry.ask} value={entry.ask}>
              <AccordionTrigger>{entry.ask}</AccordionTrigger>
              <AccordionContent className="text-white/80">{entry.answer}</AccordionContent>
            </AccordionItem>
          ))}
        </Accordion>
      </div>
    </section>
  );
}
