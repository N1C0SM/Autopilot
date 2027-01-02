import { useRef, useState } from "react";
import { Check, Users } from "lucide-react";
import { toast } from "sonner";
import ResponsiveSheet from "@/app/components/dashboard/ResponsiveSheet";
import { FriendFace } from "@/app/components/habit/Friends";
import { Button } from "@/shared/components/ui/button";
import { knownGroups } from "@/shared/lib/friendGroups";
import { IMAGE_COPY, refreshGroupChats, sendImages } from "@/shared/lib/groupChat";
import { hapticNotify, hapticTap } from "@/shared/lib/native";

/** «Enviar a un grupo», debajo de «Compartir»: la tarjeta entra en el chat (`SendToGroupButton` en la app). Sin grupos no se enseña. */
export default function SendToGroup({ make }: { /** Dibuja lo que se manda: una imagen o todas las del carrusel. */ make: () => Promise<Blob | Blob[]> }) {
  const [open, setOpen] = useState(false);
  const [sent, setSent] = useState<Record<string, "sending" | "sent">>({});
  const image = useRef<Promise<Blob | Blob[]> | null>(null);
  const groups = (knownGroups() ?? []).filter((group) => group.joined);
  if (!groups.length) return null;

  const show = () => { void hapticTap(); setSent({}); image.current = make(); image.current.catch(() => undefined); setOpen(true); };
  const send = async (id: string) => {
    void hapticTap();
    setSent((was) => ({ ...was, [id]: "sending" }));
    const answer = await (image.current ?? make()).then((made) => sendImages(id, crypto.randomUUID(), Array.isArray(made) ? made : [made]), () => "error" as const);
    if (answer === "sent") { void hapticNotify("success"); setSent((was) => ({ ...was, [id]: "sent" })); void refreshGroupChats(); return; }
    void hapticNotify("error");
    setSent(({ [id]: _gone, ...rest }) => rest);
    toast.error(answer === "limit" ? IMAGE_COPY.limit : IMAGE_COPY.failed);
  };
  return (
    <>
      <Button type="button" variant="secondary" size="lg" className="w-full" onClick={show}><Users aria-hidden="true" />{IMAGE_COPY.button}</Button>
      <ResponsiveSheet open={open} onOpenChange={setOpen} title={IMAGE_COPY.title} description={IMAGE_COPY.note}>
        <ul className="surface-card mb-6 px-4">
          {groups.map((group) => (
            <li key={group.id} className="flex min-h-[60px] items-center gap-3 [&+li]:sep-t">
              <FriendFace name={group.name} url={group.photo_url} size={40} />
              <span className="min-w-0 flex-1 truncate type-headline">{group.name}</span>
              {sent[group.id] === "sent"
                ? <span role="status" className="flex min-h-11 items-center gap-1.5 type-subhead font-semibold text-muted-foreground"><Check className="h-4 w-4" aria-hidden="true" />{IMAGE_COPY.sent}</span>
                : <Button type="button" className="h-11 px-5" disabled={sent[group.id] === "sending"} aria-label={`Enviar a ${group.name}`} onClick={() => void send(group.id)}>{IMAGE_COPY.send}</Button>}
            </li>
          ))}
        </ul>
      </ResponsiveSheet>
    </>
  );
}
