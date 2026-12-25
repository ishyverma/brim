"use client";

import dynamic from "next/dynamic";

/** The words come first. The sand is raked when they are there. */
export const Ground = dynamic(() => import("./garden"), { ssr: false });
