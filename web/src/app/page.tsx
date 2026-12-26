import { Clips } from "@/components/clips/clips";
import { Ending } from "@/components/ending/ending";
import { Focus } from "@/components/focus/focus";
import { Ground } from "@/components/shared/ground";
import { Menus } from "@/components/menus/menus";
import { Header } from "@/components/nav/header";
import { Opening } from "@/components/opening/opening";
import { Questions } from "@/components/questions";
import { Speed } from "@/components/speed/speed";
import { Windows } from "@/components/windows/windows";
import { World } from "@/components/world/world";

export default function Page() {
  return (
    <>
      <a
        href="#main"
        className="fixed top-2 left-2 z-60 -translate-y-20 rounded-full bg-bark px-4 py-2 font-semibold text-white focus:translate-y-0"
      >
        Skip to the page
      </a>
      <Ground />
      <Header />
      <main id="main">
        <Opening />
        <Menus />
        <Windows />
        <Focus />
        <World />
        <Clips />
        <Speed />
        <Questions />
      </main>
      <Ending />
    </>
  );
}
