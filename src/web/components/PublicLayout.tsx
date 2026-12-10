import { AppLink } from "@/shared/ui/AppLink";
import { useEffect, useState, type ReactNode } from "react";
import { Link, NavLink, useLocation } from "react-router-dom";
import { Helmet } from "react-helmet-async";
import { Menu } from "lucide-react";
import { Button } from "@/shared/components/ui/button";
import { Sheet, SheetContent, SheetDescription, SheetTitle, SheetTrigger } from "@/shared/components/ui/sheet";
import { ListGroup, ListRow } from "@/shared/components/ui/list";
import { hapticTap } from "@/shared/lib/native";
import { track } from "@/shared/lib/analytics";
import { supabase } from "@/shared/integrations/supabase/client";
import { socialLinkList } from "@/shared/lib/socialLinks";
import { BrandMark } from "@/shared/components/ui/brand-mark";
import AppStoreBadges from "@/web/components/AppStoreBadges";
import { usePlanAvailability } from "@/shared/lib/planCatalog";

const navigation = [
  ["/como-funciona", "Producto"], ["/recursos", "Academia"], ["/planes", "Planes"],
  ["/preguntas-frecuentes", "Soporte"],
] as const;

export default function PublicLayout({ title, description, children }: { title: string; description: string; children: ReactNode }) {
  const [menuOpen, setMenuOpen] = useState(false);
  const { pathname, hash } = useLocation();
  const [showApp, setShowApp] = useState(false);
  /** El producto B2B está apagado por defecto: si no hay plan público, no se anuncia. */
  const [showTrainers, setShowTrainers] = useState(false);
  const [socials, setSocials] = useState<ReturnType<typeof socialLinkList>>([]);
  const { coach } = usePlanAvailability();
  const visibleSocials = socials.filter((s) => coach || s.key !== "whatsapp");
  useEffect(() => {
    let alive = true;
    void supabase.rpc("get_trainer_plan_public").then(({ data }) => {
      if (alive) setShowTrainers(Array.isArray(data) && data.length > 0);
    });
    return () => { alive = false; };
  }, []);
  useEffect(() => {
    let alive = true;
    void supabase.rpc("get_social_links_public").then(({ data }) => { if (alive) setSocials(socialLinkList(data)); });
    return () => { alive = false; };
  }, []);
  useEffect(() => {
    let alive = true;
    void supabase.rpc("get_public_settings").then(({ data }) => {
      const row = Array.isArray(data) ? data[0] : data;
      if (alive && row) setShowApp(row.show_app_download !== false);
    });
    return () => { alive = false; };
  }, []);
  useEffect(() => {
    let observer: MutationObserver | undefined;
    const scrollToAnchor = () => {
      const target = hash ? document.getElementById(hash.slice(1)) : null;
      if (!target) return false;
      target.scrollIntoView({ block: "start" });
      observer?.disconnect();
      return true;
    };
    const frame = requestAnimationFrame(() => {
      if (scrollToAnchor()) return;
      window.scrollTo(0, 0);
      if (hash) {
        // The demo may arrive after the lazy page has loaded.
        observer = new MutationObserver(scrollToAnchor);
        observer.observe(document.getElementById("contenido") || document.body, { childList: true, subtree: true });
      }
    });
    return () => { cancelAnimationFrame(frame); observer?.disconnect(); };
  }, [pathname, hash]);

  return <div className="min-h-screen bg-background text-foreground">
    <Helmet>
      <title>{title} · Autopilot</title>
      <meta name="description" content={description} />
      <link rel="canonical" href={`https://autopilotplan.com${pathname}`} />
      <meta property="og:title" content={`${title} · Autopilot`} />
      <meta property="og:description" content={description} />
      <meta property="og:url" content={`https://autopilotplan.com${pathname}`} />
      <meta property="og:type" content="website" />
      <meta property="og:image" content="https://autopilotplan.com/og-image.png" />
      <meta name="twitter:title" content={`${title} · Autopilot`} />
      <meta name="twitter:description" content={description} />
      <meta name="twitter:image" content="https://autopilotplan.com/og-image.png" />
    </Helmet>
    <a href="#contenido" className="sr-only focus:not-sr-only focus:fixed focus:left-4 focus:top-2 focus:z-[60] focus:bg-background focus:p-3">Saltar al contenido</a>
    <header className="app-chrome sep-b sticky top-0 z-50 pt-safe">
      {/* La cabecera manda por jerarquía, no por tamaño: logotipo con más peso, enlaces
          de 14 px en gris y un único acento dorado (la acción), con un filete que separa
          el acceso de la navegación. Antes los siete elementos pesaban lo mismo. */}
      <div className="container mx-auto flex h-14 min-w-0 items-center justify-between gap-2 px-4 lg:h-16 lg:px-6">
        <Link to="/" aria-label="Autopilot, inicio" className="inline-flex min-h-11 items-center text-foreground transition-opacity active:opacity-60"><BrandMark size={34} /></Link>
        <nav aria-label="Navegación principal" className="hidden flex-1 items-center md:flex"><span className="flex-1" />
          {navigation.map(([to, label]) => (
            <NavLink key={to} to={to} className={({ isActive }) => `relative inline-flex min-h-11 items-center px-3 text-[14px] lg:px-5 font-medium transition-colors active:opacity-60 ${isActive ? "text-foreground" : "text-muted-foreground hover:text-foreground"}`}>
              {({ isActive }) => (
                <>
                  {label}
                  <span
                    aria-hidden="true"
                    className={`absolute inset-x-3 bottom-2 h-[2px] rounded-full bg-primary transition-opacity duration-150 ${isActive ? "opacity-100" : "opacity-0"}`}
                  />
                </>
              )}
            </NavLink>
          ))}
          <span className="flex-1" />
          <AppLink to="/login" className="ml-auto inline-flex h-11 items-center rounded-full border border-foreground/30 px-5 type-headline transition-colors hover:bg-foreground/5">Iniciar sesión</AppLink>
          <AppLink to="/onboarding" onClick={() => { void hapticTap(); track("cta_click", { cta: "free_signup", source: "header" }); }} className="ml-2 inline-flex h-11 items-center rounded-full bg-primary px-5 lg:ml-4 type-headline text-primary-foreground transition-opacity hover:opacity-90">Empezar gratis</AppLink>
        </nav>
        <div className="flex items-center gap-1 md:hidden">
          <AppLink to="/onboarding" onClick={() => { void hapticTap(); track("cta_click", { cta: "free_signup", source: "header" }); }} className="inline-flex h-11 items-center rounded-full bg-primary px-4 type-headline text-primary-foreground">Empezar gratis</AppLink>
          <Sheet open={menuOpen} onOpenChange={setMenuOpen}>
            <SheetTrigger asChild><Button variant="ghost" size="icon" aria-label="Abrir menú" onClick={() => void hapticTap()}><Menu className="h-6 w-6" strokeWidth={2} /></Button></SheetTrigger>
            <SheetContent className="w-[min(90vw,360px)] overflow-y-auto px-4" onOpenAutoFocus={(e) => e.preventDefault()}>
              <SheetTitle>AUTOPILOT</SheetTitle>
              <SheetDescription>Elige qué quieres consultar.</SheetDescription>
              <nav aria-label="Menú móvil" className="mt-6 space-y-6">
                <ListGroup inset>
                  <ListRow to="/" chevron title={<span className={pathname === "/" ? "text-primary" : undefined}>Inicio</span>} onClick={() => setMenuOpen(false)} />
                  {navigation.map(([to, label]) => <ListRow key={to} to={to} chevron title={<span className={pathname === to ? "text-primary" : undefined}>{label}</span>} onClick={() => setMenuOpen(false)} />)}
                  {showApp && <ListRow to="/app" chevron title="App móvil" onClick={() => setMenuOpen(false)} />}
                </ListGroup>
                <ListGroup inset>
                  <ListRow to="/login" chevron title="Iniciar sesión" onClick={() => setMenuOpen(false)} />
                </ListGroup>
              </nav>
            </SheetContent>
          </Sheet>
        </div>
      </div>
    </header>
    <main id="contenido" className="reveal-sections min-w-0 scroll-mt-20">{children}</main>
    <footer className="sep-t px-5 pb-[calc(2rem+var(--safe-bottom))] pt-14 sm:px-8 sm:pt-20">
      <div className="container mx-auto max-w-6xl">
        {/* En móvil, dos columnas de enlaces y redes en línea: el pie pasa de ~1.100 px a ~600. */}
        <div className="grid grid-cols-2 gap-x-6 gap-y-10 sm:grid-cols-[1.4fr_1fr_1fr_1fr] sm:gap-10">
          <div className="col-span-2 sm:col-span-1">
            <Link to="/" aria-label="Autopilot, inicio" className="inline-flex items-center gap-2 text-[20px] font-bold tracking-[0.01em] text-foreground"><BrandMark size={26} />AUTOPILOT</Link>
            <p className="mt-3 max-w-xs type-subhead text-muted-foreground">Entrena con plan. Registra cada serie. Mira cómo progresas.</p>
            <Button variant="tinted" asChild className="mt-6"><AppLink to="/onboarding" onClick={() => void hapticTap()}>Crear mi rutina gratis</AppLink></Button>
            <AppStoreBadges size="compact" align="start" className="mt-5" />
          </div>
          {[
            ["Producto", [["/como-funciona", "Cómo funciona"], ["/planes", "Planes"], ...(showApp ? [["/app", "App móvil"]] : []), ...(showTrainers ? [["/para-entrenadores", "Para entrenadores"]] : [])]],
            ["Recursos", [["/recursos", "Guías en PDF"], ["/blog", "Blog"], ["/preguntas-frecuentes", "Ayuda"], ["/equipo", "Equipo"]]],
          ].map(([heading, links]) => <nav key={heading as string} aria-label={heading as string}>
            <p className="type-footnote font-semibold text-foreground">{heading as string}</p>
            <ul className="mt-2">{(links as string[][]).map(([to, label]) => <li key={to}><Link to={to} className="inline-flex min-h-11 items-center type-subhead text-muted-foreground transition-colors hover:text-foreground active:opacity-60">{label}</Link></li>)}</ul>
          </nav>)}
          <div className="col-span-2 sm:col-span-1">
            <p className="type-footnote font-semibold text-foreground">Síguenos</p>
            <ul className="mt-1 flex flex-wrap gap-x-5 sm:mt-2 sm:block">
              {visibleSocials.map((l) => <li key={l.key}><a href={l.url} target="_blank" rel="noopener noreferrer me" className="inline-flex min-h-11 items-center type-subhead text-muted-foreground transition-colors hover:text-foreground active:opacity-60">{l.label}</a></li>)}
              <li><Link to="/connect" className="inline-flex min-h-11 items-center type-subhead text-muted-foreground transition-colors hover:text-foreground active:opacity-60">Conectar con IA</Link></li>
            </ul>
          </div>
        </div>
        <div className="sep-t mt-10 flex flex-col gap-1 pt-5 type-footnote text-muted-foreground sm:mt-12 sm:flex-row sm:items-center sm:justify-between sm:pt-6">
          <p><span className="font-semibold text-foreground">Autopilot</span> · {new Date().getFullYear()}</p>
          {/* Dos columnas en móvil: los cinco enlaces legales quedaban en 3 + 2 con
              huecos de 44 px y una línea huérfana. */}
          <nav aria-label="Información legal" className="grid grid-cols-2 gap-x-5 sm:flex sm:flex-wrap sm:gap-x-5">
            {[["aviso-legal", "Aviso legal"], ["terminos", "Términos"], ["privacidad", "Privacidad"], ["cookies", "Cookies"], ["disclaimer-medico", "Información de salud"]].map(([slug, label]) => <Link key={slug} className="inline-flex min-h-11 items-center transition-colors hover:text-foreground active:opacity-60" to={`/legal/${slug}`}>{label}</Link>)}
          </nav>
        </div>
      </div>
    </footer>
  </div>;
}
