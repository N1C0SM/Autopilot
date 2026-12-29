import type { Greeting } from "@/shared/lib/greetings";

/** Título de la pestaña y, encima, la línea con su dato (`GreetingHeader` en la app). */
export default function GreetingHeader({ greeting }: { greeting: Greeting }) {
  return (
    <div className="flex flex-col-reverse">
      <p className="type-large-title">{greeting.title}</p>
      {greeting.detail && <p className="type-subhead text-muted-foreground">{greeting.detail}</p>}
    </div>
  );
}
