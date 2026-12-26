"use client";

import { useEffect, useRef, useState } from "react";

import { useMedia } from "@/lib/use-media";
import { cn } from "@/lib/utils";

import { type FilmName, films } from "./films";
import { usePlaying } from "./playing";

const HEVC = 'video/mp4; codecs="hvc1.1.6.L153.B0"';

/** Whether this computer plays the large film without an effort. Asked once. */
let large: Promise<boolean> | undefined;
const playsLarge = () =>
  (large ??= (async () => {
    try {
      const info = await navigator.mediaCapabilities.decodingInfo({
        type: "file",
        video: { contentType: HEVC, width: 3840, height: 2160, bitrate: 8_000_000, framerate: 60 },
      });
      return info.supported && info.smooth && info.powerEfficient;
    } catch {
      return false;
    }
  })());

/** The file that has as many points as the screen, and not many more. */
async function pick(name: FilmName, tall: boolean, share: number) {
  const saving = (navigator as { connection?: { saveData?: boolean } }).connection?.saveData;
  const good = await playsLarge();
  if (tall) return `/films/${name}-tall${good ? "-hevc" : ""}.mp4`;
  const points = window.innerWidth * window.devicePixelRatio * share;
  return `/films/${name}${good && points > 2200 && !saving ? "-4k" : ""}.mp4`;
}

type ReelProps = {
  name: FilmName;
  /** It may be fetched. Before that there is nothing but the first picture. */
  near: boolean;
  /** It is its turn. */
  on: boolean;
  /** How much of the width of the screen it takes at most. */
  share?: number;
  /** Told when it has been through. Without that, or when the answer is `true`, it begins again. */
  onEnd?: (() => boolean) | undefined;
  className?: string;
};

/** A film of Brim. It fills what it is in, starts from the beginning when its turn comes, and goes round. */
export function Reel({ name, near, on, share = 1, onEnd, className }: ReelProps) {
  const film = films[name];
  const video = useRef<HTMLVideoElement>(null);
  const tall = useMedia("(orientation: portrait)");
  const [source, setSource] = useState<string>();
  const [shown, setShown] = useState(false);
  const plays = usePlaying() && on;
  const position = tall ? "50% 100%" : `${film.keep[0] * 100}% ${film.keep[1] * 100}%`;

  useEffect(() => {
    if (!near) return;
    let gone = false;
    void pick(name, tall, share).then((file) => !gone && setSource(file));
    return () => {
      gone = true;
    };
  }, [name, near, share, tall]);

  useEffect(() => {
    const element = video.current;
    if (!element || !source || !plays) return;
    element.currentTime = 0;
    // A browser that saves power may say no. The first picture is there all the same.
    element.play().catch(() => {});
    return () => element.pause();
  }, [plays, source]);

  return (
    <div className={cn("relative overflow-hidden bg-bark-deep", className)}>
      <picture>
        <source media="(orientation: portrait)" srcSet={`/films/${name}-tall.webp`} />
        <img
          src={`/films/${name}.webp`}
          alt={film.about}
          width={1920}
          height={Math.round(1920 / film.ratio)}
          loading="lazy"
          decoding="async"
          draggable={false}
          className="absolute inset-0 size-full object-cover"
          style={{ objectPosition: position }}
        />
      </picture>
      {source && (
        <video
          ref={video}
          key={source}
          src={source}
          muted
          loop={!onEnd}
          onEnded={(event) => {
            if (onEnd?.()) void event.currentTarget.play();
          }}
          playsInline
          preload="auto"
          disablePictureInPicture
          disableRemotePlayback
          aria-hidden="true"
          tabIndex={-1}
          onLoadedData={() => setShown(true)}
          // What cannot be played after all is there in the format everything plays.
          onError={() => setSource((was) => was?.replace(/-4k|-hevc/, ""))}
          className={cn("absolute inset-0 size-full object-cover", !shown && "invisible")}
          style={{ objectPosition: position }}
        />
      )}
    </div>
  );
}
