import { useEffect, useRef, useState } from "react";
import { Plus } from "lucide-react";
import { toast } from "sonner";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { lastWorkoutCards } from "@/app/components/dashboard/lastWorkoutCards";
import { renderCard } from "@/app/components/dashboard/WorkoutStoryShare";
import { Carousel } from "@/app/components/habit/ChatImage";
import { renderScanStory } from "@/app/components/scan/ScanShareCard";
import { RoutinePhoto } from "@/app/components/session/SessionCover";
import { Button } from "@/shared/components/ui/button";
import { DropdownMenu, DropdownMenuContent, DropdownMenuItem, DropdownMenuTrigger } from "@/shared/components/ui/dropdown-menu";
import { Spinner } from "@/shared/components/ui/spinner";
import { supabase } from "@/shared/integrations/supabase/client";
import { useLightMedia } from "@/shared/lib/exerciseLightMedia";
import { ATTACH_COPY, IMAGE_COPY, chatRoutineLine, sendImages } from "@/shared/lib/groupChat";
import { hapticNotify, hapticTap } from "@/shared/lib/native";
import { myRoutines } from "@/shared/lib/myRoutines";
import type { LibraryRoutine } from "@/shared/lib/routineLibrary";
import { shareRoutineWithGroup } from "@/shared/lib/routineShares";
import type { ScanResultData } from "@/shared/lib/scanResultFormat";
import { signedUrlsWithExpiry } from "@/shared/lib/storageSign";
import { STORY_INK } from "@/shared/lib/storyCanvas";

/** Las tarjetas de tu último entreno, todas; `null` si aún no hay. */
async function lastWorkout(userId: string, light: boolean): Promise<Blob[] | null> {
  const cards = await lastWorkoutCards(userId);
  if (!cards) return null;
  const made: Blob[] = [];
  for (const card of cards) made.push(await renderCard(card, light));
  return made;
}
/** La tarjeta de tu último escáner, con su foto; `null` si aún no hay. */
async function lastScan(userId: string, light: boolean): Promise<Blob[] | null> {
  const { data, error } = await supabase.from("scan_history").select("id, result").eq("user_id", userId).order("taken_at", { ascending: false }).limit(1);
  if (error) throw error;
  const scan = data?.[0];
  if (!scan?.result) return null;
  const { data: photos } = await supabase.from("progress_photos").select("photo_url").eq("scan_history_id", scan.id).order("created_at", { ascending: true }).limit(1);
  const path = photos?.[0]?.photo_url;
  const photo = path ? (await signedUrlsWithExpiry("progress-photos", [path])).urls.get(path) : null;
  return [await renderScanStory(scan.result as unknown as ScanResultData, { photo }, light ? STORY_INK.light : STORY_INK.dark)];
}
type Draft = { kind: "image"; title: string; blobs: Blob[] | null; urls: string[] } | { kind: "routines"; list: LibraryRoutine[] | null };

/** El «+» del chat (`ChatAttach` en la app): una foto, tu último entreno, tu último escáner o una rutina tuya. Nada sale sin verlo antes. */
export default function ChatAttach({ groupId, userId, onSent }: { groupId: string; userId: string; onSent: () => void }) {
  const [draft, setDraft] = useState<Draft | null>(null);
  const [busy, setBusy] = useState<string | null>(null);
  const file = useRef<HTMLInputElement>(null);
  /** Lo que tardaba en prepararse no aparece si ya has cerrado. */
  const turn = useRef(0);
  const light = useLightMedia().light;
  const urls = draft?.kind === "image" ? draft.urls : null;
  useEffect(() => () => urls?.forEach((url) => URL.revokeObjectURL(url)), [urls]);

  const close = () => { turn.current += 1; setDraft(null); setBusy(null); };
  const image = async (title: string, make: () => Promise<Blob[] | null>, none: string) => {
    void hapticTap();
    const mine = ++turn.current;
    setDraft({ kind: "image", title, blobs: null, urls: [] });
    const blobs = await make().catch(() => undefined);
    if (mine !== turn.current) return;
    if (!blobs?.length) { close(); toast.message(blobs === null ? none : ATTACH_COPY.failed); return; }
    setDraft({ kind: "image", title, blobs, urls: blobs.map((blob) => URL.createObjectURL(blob)) });
  };
  const routines = async () => {
    void hapticTap();
    const mine = ++turn.current;
    setDraft({ kind: "routines", list: null });
    const list = await myRoutines(userId).catch(() => []);
    if (mine === turn.current) setDraft({ kind: "routines", list });
  };
  const send = async (key: string, job: () => Promise<"sent" | "limit" | "error">) => {
    void hapticTap();
    setBusy(key);
    const answer = await job();
    setBusy(null);
    if (answer === "sent") { void hapticNotify("success"); close(); onSent(); return; }
    void hapticNotify("error");
    toast.error(answer === "limit" ? IMAGE_COPY.limit : IMAGE_COPY.failed);
  };
  const blobs = draft?.kind === "image" ? draft.blobs : null;

  return (
    <>
      <DropdownMenu>
        <DropdownMenuTrigger aria-label={ATTACH_COPY.button} className="flex h-12 w-12 shrink-0 items-center justify-center rounded-[14px] bg-secondary active:opacity-60"><Plus className="h-5 w-5" aria-hidden="true" /></DropdownMenuTrigger>
        <DropdownMenuContent align="start" side="top">
          <DropdownMenuItem onSelect={() => file.current?.click()}>{ATTACH_COPY.photo}</DropdownMenuItem>
          <DropdownMenuItem onSelect={() => void image(ATTACH_COPY.workout, () => lastWorkout(userId, light), ATTACH_COPY.noWorkout)}>{ATTACH_COPY.workout}</DropdownMenuItem>
          <DropdownMenuItem onSelect={() => void image(ATTACH_COPY.scan, () => lastScan(userId, light), ATTACH_COPY.noScan)}>{ATTACH_COPY.scan}</DropdownMenuItem>
          <DropdownMenuItem onSelect={() => void routines()}>{ATTACH_COPY.routine}</DropdownMenuItem>
        </DropdownMenuContent>
      </DropdownMenu>
      <input ref={file} type="file" accept="image/*" className="hidden" aria-hidden="true" tabIndex={-1}
        onChange={(event) => { const picked = event.target.files?.[0]; event.target.value = ""; if (picked) void image(ATTACH_COPY.photo, async () => [picked], ""); }} />
      <ResponsiveSheet open={draft !== null} onOpenChange={(open) => { if (!open) close(); }} title={draft?.kind === "image" ? draft.title : ATTACH_COPY.routine}>
        {draft?.kind === "image" && (
          <div className="flex min-h-0 flex-col gap-4 pb-6">
            <div className="flex min-h-[240px] flex-1 items-center justify-center">
              {draft.urls.length > 1
                ? <Carousel count={draft.urls.length} className="w-full max-w-[420px]" render={(page) => <img src={draft.urls[page]} alt={`Tarjeta ${page + 1}, lo que vas a enviar`} className="max-h-[56dvh] max-w-full rounded-[20px] object-contain" />} />
                : draft.urls.length ? <img src={draft.urls[0]} alt="Lo que vas a enviar" className="max-h-[56dvh] max-w-full rounded-[20px] object-contain animate-in fade-in" /> : <Spinner />}
            </div>
            <Button type="button" variant="hero" size="lg" className="w-full" disabled={!blobs || busy !== null} onClick={() => { if (blobs) void send("image", () => sendImages(groupId, crypto.randomUUID(), blobs)); }}>{busy ? <Spinner /> : IMAGE_COPY.send}</Button>
          </div>
        )}
        {draft?.kind === "routines" && (draft.list === null ? <div className="flex min-h-[240px] items-center justify-center"><Spinner /></div>
          : !draft.list.length ? <p className="py-10 text-center type-subhead text-muted-foreground">{ATTACH_COPY.noRoutine}</p> : (
            <ul className="min-h-0 overflow-y-auto pb-6">
              {draft.list.map((routine) => (
                <li key={routine.id} className="flex min-h-[72px] items-center gap-3 [&+li]:sep-t">
                  <RoutinePhoto url={routine.sessions.find((s) => s.cover_url)?.cover_url} days={routine.sessions} className="h-14 !w-20 shrink-0 rounded-[12px] !px-1 !py-1" />
                  <span className="min-w-0 flex-1"><span className="block truncate type-headline">{routine.name}</span><span className="block truncate type-footnote text-muted-foreground">{chatRoutineLine(routine.sessions)}</span></span>
                  <Button type="button" className="h-11 px-5" disabled={busy !== null} aria-label={`Enviar ${routine.name}`}
                    onClick={() => void send(routine.id, async () => ((await shareRoutineWithGroup(supabase as unknown as Parameters<typeof shareRoutineWithGroup>[0], groupId, routine)) ? "sent" : "error"))}>{busy === routine.id ? <Spinner /> : IMAGE_COPY.send}</Button>
                </li>
              ))}
            </ul>
          ))}
      </ResponsiveSheet>
    </>
  );
}
