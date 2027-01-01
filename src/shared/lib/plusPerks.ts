import { groupedInt } from "@/shared/lib/workoutSummaryFormat";
import { formatDecimal } from "@/shared/lib/numberFormat";

/** Lo tuyo, para que la oferta de Plus hable de ti y no en general. Lo que falta se dice como siempre. */
export interface PlusFacts {
  kcal?: number | null;
  /** La serie con kilos más reciente. */
  last?: { name: string; weight: string; reps: number } | null;
  score?: number | null;
  friends?: string[];
}
export interface PlusPerk { id: "meals" | "scan" | "load" | "rank"; title: string; detail: string }

const first = (name: string) => name.trim().split(" ")[0];

/** «Tú contra Nico y Ana»: hasta dos nombres; a partir de tres, cuántos sois. */
export const rivals = (friends: string[] = []): string | null =>
  friends.length === 0 ? null
    : friends.length === 1 ? `Tú contra ${first(friends[0])}`
      : friends.length === 2 ? `Tú contra ${first(friends[0])} y ${first(friends[1])}`
        : `Tú contra tus ${friends.length} amigos`;

/** Lo que añade Plus, con tus datos delante (`PlusFacts.perks` en la app: mismos textos). */
export const plusPerks = ({ kcal, last, score, friends }: PlusFacts = {}): PlusPerk[] => {
  const against = rivals(friends);
  return [
    { id: "meals", title: "Nutrición", detail: kcal ? `Tus ${groupedInt(kcal)} kcal, en comidas con lo que te gusta` : "Tus comidas de cada día, solo con lo que te gusta" },
    { id: "scan", title: "Escáner completo y sin límite", detail: score ? `Tu ${formatDecimal(score)}, músculo a músculo, y qué hacer para subirlo` : "Tu físico a fondo y un plan listo para aplicar" },
    { id: "load", title: "Progresión de cargas", detail: last ? `Última vez, ${last.name}: ${last.weight} kg × ${last.reps}. Te digo cuánto toca hoy` : "Cuánto peso subir, según tus registros" },
    { id: "rank", title: "Ranking con amigos", detail: against ? `${against}: quién entrena más y quién gana en cada músculo` : "Quién entrena más y quién gana en cada músculo" },
  ];
};

/** El día del primer cobro con siete días gratis. */
export const firstCharge = (from = new Date()): string => {
  const day = new Date(from.getFullYear(), from.getMonth(), from.getDate() + 7);
  return day.toLocaleDateString("es-ES", { day: "numeric", month: "long" });
};
