import { Check, X } from "lucide-react";
import { usePlanAvailability } from "@/shared/lib/planCatalog";
import { euro } from "@/shared/lib/planCatalogCore";

/** comparison of features across plans - visible, clear, no jargon */
const PlanDifferences = () => {
  const p = usePlanAvailability();
  
  type Value = boolean | string;
  /** Una fila por característica y el valor de cada plan en la MISMA fila (antes se emparejaban
   *  por posición y, como las listas no iban en el mismo orden, la tabla mezclaba cosas). */
  type Group = "Entrenamiento" | "Nutrición" | "Tu físico" | "Amigos" | "Acompañamiento";
  /** Donde los dos planes dan algo, se dice QUÉ da cada uno: un «sí» y un «no» no cuentan qué cambia al pagar. */
  const rows: { text: string; group: Group; free: Value; plus: Value; coach: Value }[] = [
    { text: "Rutina, registro, historial y récords", group: "Entrenamiento", free: true, plus: true, coach: true },
    { text: "Los kilos de cada serie", group: "Entrenamiento", free: "Los de la última vez", plus: "Los que tocan hoy", coach: "Los que tocan hoy" },
    { text: "Calorías y macros para tu objetivo", group: "Nutrición", free: true, plus: true, coach: true },
    { text: "Qué comer cada día, con lo que te gusta", group: "Nutrición", free: false, plus: true, coach: true },
    { text: "Escáner con una foto", group: "Tu físico", free: "Cada 4 semanas: tu nota y 2 mejoras", plus: "Sin límite: músculo a músculo y qué hacer", coach: "Sin límite: músculo a músculo y qué hacer" },
    { text: "Entrenar con amigos", group: "Amigos", free: "Grupos y rutinas", plus: "Y quién va ganando", coach: "Y quién va ganando" },
    { text: "Revisión humana de tu plan", group: "Acompañamiento", free: false, plus: false, coach: true },
  ];
  const plans = [
    { key: "free" as const, name: "Free", price: 0, tagline: "Tu rutina, tu registro y tus macros." },
    p.plus && { key: "plus" as const, name: p.plusName, price: p.plusPrice, tagline: "Tu escáner completo y tus comidas." },
    p.coach && { key: "coach" as const, name: p.coachName, price: p.coachPrice, tagline: "Plus con revisión humana." },
  ].filter(Boolean) as { key: "free" | "plus" | "coach"; name: string; price: number; tagline: string }[];
  // Una fila que ningún plan visible incluye es de un plan oculto: no se anuncia.
  const visibleRows = rows.filter((r) => plans.some((pl) => r[pl.key] !== false));
  const cell = (v: Value, paid: boolean, compact = false) => typeof v === "string"
    ? <span className={`text-balance text-center ${compact ? "type-footnote" : "type-subhead"} ${paid ? "font-semibold text-foreground" : "text-muted-foreground"}`}>{v}</span>
    : v
      ? <><Check className={`${compact ? "h-4 w-4" : "h-5 w-5"} shrink-0 text-primary`} aria-hidden="true" /><span className={compact ? "sr-only" : "type-subhead font-medium"}>Sí</span></>
      : <><X className={`${compact ? "h-4 w-4" : "h-5 w-5"} shrink-0 text-muted-foreground/50`} aria-hidden="true" /><span className={compact ? "sr-only" : "type-subhead text-muted-foreground"}>No</span></>;

  return (
    <section className="mt-14 py-6">
      <div className="">
        <div className="max-w-3xl">
          <h2 className="text-[clamp(30px,4vw,48px)] font-semibold leading-[1.06] tracking-[-0.03em]">Elige según lo que necesitas</h2>
          <p className="mt-4 type-body text-muted-foreground">
            Empieza gratis con tu rutina, tus macros y un escáner básico. Con Plus ves tu escáner completo y tus comidas de cada día.
          </p>
        </div>

        {/* Móvil: cabecera con los planes una sola vez y una rejilla alineada por columnas.
            Antes cada fila repetía «Free / Plus» y no había forma de comparar de un vistazo. */}
        <div className="mt-10 md:hidden">
          <div
            className="grid items-end gap-x-3 border-b border-border pb-3"
            style={{ gridTemplateColumns: `1fr repeat(${plans.length}, minmax(0, 6rem))` }}
          >
            <p className="type-footnote text-muted-foreground">Incluido en</p>
            {plans.map((pl) => (
              <p
                key={pl.key}
                className={`text-center type-footnote font-semibold ${pl.price === 0 ? "text-muted-foreground" : "text-primary"}`}
              >
                {pl.name}
              </p>
            ))}
          </div>

          {(["Entrenamiento", "Nutrición", "Tu físico", "Amigos", "Acompañamiento"] as const).map((group) => {
            const groupRows = visibleRows.filter((r) => r.group === group);
            if (!groupRows.length) return null;
            return (
              <div key={group}>
                <p className="pt-5 pb-1 type-kicker text-muted-foreground">{group}</p>
                {groupRows.map((row) => (
                  <div
                    key={row.text}
                    className="grid items-center gap-x-3 border-b border-border/60 py-3 last:border-b-0"
                    style={{ gridTemplateColumns: `1fr repeat(${plans.length}, minmax(0, 6rem))` }}
                  >
                    <p className="type-subhead text-foreground">{row.text}</p>
                    {plans.map((pl) => (
                      <div key={pl.key} className="flex justify-center">
                        {cell(row[pl.key], pl.price > 0, true)}
                      </div>
                    ))}
                  </div>
                ))}
              </div>
            );
          })}
        </div>

        <div className="mt-10 hidden overflow-x-auto md:block">
          <div className="min-w-[800px]">
            <table className="w-full border-collapse text-left">
              <thead>
                <tr>
                  <th className="pb-4 pr-6 type-subhead text-muted-foreground min-w-[180px]">Característica</th>
                  {plans.map((pl) => (
                    <th key={pl.name} className="pb-4 type-subhead min-w-[220px]">
                      <div className="text-center">
                        <h3 className="type-title3 text-foreground">{pl.name}</h3>
                        <p className="mt-2 type-subhead text-muted-foreground">{pl.tagline}</p>
                        <div className="mt-3 flex justify-center items-baseline gap-1.5">
                          <span className={`type-figure text-[26px] font-bold leading-none tabular-nums ${pl.price === 0 ? "text-primary" : "text-foreground"}`}>
                            {pl.price === 0 ? "Gratis" : euro(pl.price)}
                          </span>
                          {pl.price > 0 && <span className="type-subhead text-muted-foreground">/mes</span>}
                        </div>
                      </div>
                    </th>
                  ))}
                </tr>
              </thead>
              <tbody className="divide-y divide-border">
                {visibleRows.map((row) => (
                  <tr key={row.text} className="group hover:bg-accent/20 transition-colors">
                    <td className="py-4 pr-6 type-subhead text-foreground">{row.text}</td>
                    {plans.map((pl) => (
                      <td key={pl.key} className="py-4 text-center">
                        <div className="flex items-center justify-center gap-2">{cell(row[pl.key], pl.price > 0)}</div>
                      </td>
                    ))}
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        </div>

        <p className="mt-8 text-center type-footnote text-muted-foreground">
          Free no caduca.{(p.plus || p.coach) && " Los planes de pago tienen 7 días de prueba: no se cobra hasta el día 8 y puedes cancelar antes desde Ajustes → Suscripción."}
        </p>
      </div>
    </section>
  );
};

export default PlanDifferences;
