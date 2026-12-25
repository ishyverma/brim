"use client";

import { Accordion as Primitive } from "radix-ui";
import type { ComponentProps } from "react";

import { cn } from "@/lib/utils";

export function Accordion(props: ComponentProps<typeof Primitive.Root>) {
  return <Primitive.Root data-slot="accordion" {...props} />;
}

export function AccordionItem({ className, ...props }: ComponentProps<typeof Primitive.Item>) {
  return (
    <Primitive.Item
      data-slot="accordion-item"
      className={cn("border-b border-white/12 last:border-b-0", className)}
      {...props}
    />
  );
}

export function AccordionTrigger({
  className,
  children,
  ...props
}: ComponentProps<typeof Primitive.Trigger>) {
  return (
    <Primitive.Header className="flex">
      <Primitive.Trigger
        data-slot="accordion-trigger"
        className={cn(
          "group flex flex-1 items-center justify-between gap-6 rounded-lg py-5 text-left text-lg font-semibold",
          className,
        )}
        {...props}
      >
        {children}
        {/* Turned over rather than round: it passes through a flat line on the way. */}
        <svg
          viewBox="0 0 16 16"
          aria-hidden="true"
          className="size-4 shrink-0 fill-none stroke-current stroke-2 transition-transform duration-180 ease-out group-data-[state=open]:-scale-y-100"
        >
          <path
            d="M3 6l5 5 5-5"
            strokeLinecap="round"
            strokeLinejoin="round"
            vectorEffect="non-scaling-stroke"
          />
        </svg>
      </Primitive.Trigger>
    </Primitive.Header>
  );
}

export function AccordionContent({
  className,
  children,
  ...props
}: ComponentProps<typeof Primitive.Content>) {
  return (
    <Primitive.Content
      data-slot="accordion-content"
      className="overflow-hidden data-[state=closed]:animate-[accordion-up_150ms_var(--ease-out)] data-[state=open]:animate-[accordion-down_200ms_var(--ease-out)]"
      {...props}
    >
      <div className={cn("max-w-[60ch] pb-6", className)}>{children}</div>
    </Primitive.Content>
  );
}
