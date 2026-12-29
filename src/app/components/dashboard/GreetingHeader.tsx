import type { Greeting } from "@/shared/lib/greetings";

/** La frase que te recibe en cada pestaña: grande, cercana y sin personajes (`GreetingHeader` en la app). */
export default function GreetingHeader({ greeting }: { greeting: Greeting }) {
  return (
    <div className="pb-1 pt-1">
      <p className="type-large-title text-balance">{greeting.title}</p>
      <p className="mt-1 type-body text-muted-foreground">{greeting.detail}</p>
    </div>
  );
}
