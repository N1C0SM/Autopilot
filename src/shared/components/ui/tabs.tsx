import * as React from "react";
import * as TabsPrimitive from "@radix-ui/react-tabs";

import { cn } from "@/shared/lib/utils";

const Tabs = TabsPrimitive.Root;

/** La cápsula de «dónde estás»: se desliza hasta el tramo activo, como el control de iOS. */
export const SegmentThumb = () => {
  const ref = React.useRef<HTMLSpanElement>(null);
  React.useLayoutEffect(() => {
    const thumb = ref.current, list = thumb?.parentElement;
    if (!thumb || !list) return;
    let first = true;
    const place = () => {
      const active = list.querySelector<HTMLElement>('[role="tab"][aria-selected="true"]');
      thumb.style.opacity = active?.offsetWidth ? "1" : "0";
      if (!active?.offsetWidth) return;
      if (first) thumb.style.transition = "none";
      Object.assign(thumb.style, { width: `${active.offsetWidth}px`, height: `${active.offsetHeight}px`, transform: `translate(${active.offsetLeft}px, ${active.offsetTop}px)` });
      if (first) { void thumb.offsetWidth; thumb.style.transition = ""; first = false; }
    };
    place();
    const changes = new MutationObserver(place);
    changes.observe(list, { attributes: true, attributeFilter: ["aria-selected"], subtree: true, childList: true });
    const size = typeof ResizeObserver === "undefined" ? null : new ResizeObserver(place);
    size?.observe(list);
    return () => { changes.disconnect(); size?.disconnect(); };
  }, []);
  return <span ref={ref} aria-hidden="true" className="segment-thumb pointer-events-none absolute left-0 top-0 rounded-full opacity-0 transition-[transform,width] duration-300 ease-ios motion-reduce:transition-none" />;
};

// El control segmentado de iOS (`Picker(.segmented)` en la app): pista gris y la opción activa en una cápsula.
const TabsList = React.forwardRef<
  React.ElementRef<typeof TabsPrimitive.List>,
  React.ComponentPropsWithoutRef<typeof TabsPrimitive.List>
>(({ className, children, ...props }, ref) => (
  <TabsPrimitive.List
    ref={ref}
    className={cn(
      "relative inline-flex h-9 items-center justify-start rounded-full bg-[hsl(var(--segment-track))] p-0.5 text-foreground",
      className,
    )}
    {...props}
  >
    <SegmentThumb />
    {children}
  </TabsPrimitive.List>
));
TabsList.displayName = TabsPrimitive.List.displayName;

const TabsTrigger = React.forwardRef<
  React.ElementRef<typeof TabsPrimitive.Trigger>,
  React.ComponentPropsWithoutRef<typeof TabsPrimitive.Trigger>
>(({ className, ...props }, ref) => (
  <TabsPrimitive.Trigger
    ref={ref}
    className={cn(
      // La cápsula mide 32 px; el ::before amplía la zona táctil a 44.
      "segment-here relative inline-flex h-full flex-1 items-center justify-center whitespace-nowrap rounded-full px-2 text-[14px] font-medium text-foreground transition-colors duration-200 ease-out data-[state=active]:font-semibold focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring disabled:pointer-events-none disabled:opacity-40 before:absolute before:inset-x-0 before:-inset-y-1.5 before:content-['']",
      className,
    )}
    {...props}
  />
));
TabsTrigger.displayName = TabsPrimitive.Trigger.displayName;

const TabsContent = React.forwardRef<
  React.ElementRef<typeof TabsPrimitive.Content>,
  React.ComponentPropsWithoutRef<typeof TabsPrimitive.Content>
>(({ className, ...props }, ref) => (
  <TabsPrimitive.Content
    ref={ref}
    className={cn(
      "mt-3 data-[state=active]:animate-in data-[state=active]:fade-in-0 duration-300 ease-out motion-reduce:animate-none ring-offset-background focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2",
      className,
    )}
    {...props}
  />
));
TabsContent.displayName = TabsPrimitive.Content.displayName;

export { Tabs, TabsList, TabsTrigger, TabsContent };
