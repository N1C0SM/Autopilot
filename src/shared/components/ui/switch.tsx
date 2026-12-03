import * as React from "react";
import * as SwitchPrimitives from "@radix-ui/react-switch";

import { cn } from "@/shared/lib/utils";

// Rediseño 12-2026: el check cuadrado dorado de la app nativa (`TrailingSwitchStyle`), no el interruptor de iOS.
// El ::before amplía la zona táctil a 44 pt.
const Switch = React.forwardRef<
  React.ElementRef<typeof SwitchPrimitives.Root>,
  React.ComponentPropsWithoutRef<typeof SwitchPrimitives.Root>
>(({ className, ...props }, ref) => (
  <SwitchPrimitives.Root
    className={cn(
      "peer relative inline-flex h-6 w-6 shrink-0 cursor-pointer items-center justify-center rounded-[7px] transition-colors duration-200 ease-out before:absolute before:-inset-[10px] before:content-[''] data-[state=checked]:bg-primary data-[state=unchecked]:border-[1.5px] data-[state=unchecked]:border-muted-foreground/45 data-[state=unchecked]:bg-transparent focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-ring focus-visible:ring-offset-2 focus-visible:ring-offset-background disabled:cursor-not-allowed disabled:opacity-40",
      className,
    )}
    {...props}
    ref={ref}
  >
    <SwitchPrimitives.Thumb
      className={cn(
        "pointer-events-none block h-[11px] w-[6px] -translate-y-[1px] rotate-45 border-b-[2.5px] border-r-[2.5px] border-primary-foreground transition-opacity duration-150 data-[state=unchecked]:opacity-0",
      )}
    />
  </SwitchPrimitives.Root>
));
Switch.displayName = SwitchPrimitives.Root.displayName;

export { Switch };
