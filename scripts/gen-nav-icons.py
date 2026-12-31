"""Iconos de la barra: Phosphor (licencia MIT), contorno y macizo de la misma familia.
Uso: npm pack @phosphor-icons/core, descomprimir y  python3 scripts/gen-nav-icons.py <carpeta assets>.
Escribe `tabIcons.tsx` (web) y los `nav-*.imageset` (iPhone)."""
import json, os, re, sys
SRC = sys.argv[1]
ICONS = [("hoy", "Today", "house"), ("entreno", "Strength", "barbell"), ("nutricion", "Nutrition", "orange"), ("progreso", "Progress", "chart-bar"),
         ("usuarios", "Users", "users"), ("gestionar", "Manage", "squares-four")]
XC = "native/Autopilot/Assets.xcassets"
out = ['/** Generado por `scripts/gen-nav-icons.py`: Phosphor (© Phosphor Icons, MIT). Los mismos que `nav-*` en la app. */',
       'interface IconProps {', '  className?: string;', '}', '',
       'const icon = (d: string) => ({ className }: IconProps) => (',
       '  <svg className={className} viewBox="0 0 256 256" fill="currentColor" aria-hidden><path d={d} /></svg>', ');', '']
for name, comp, src in ICONS:
    for kind, suffix, label in (("regular", "", ""), ("fill", "-fill", "Fill")):
        svg = open(f"{SRC}/{kind}/{src}{'-fill' if kind == 'fill' else ''}.svg").read()
        d = "".join(re.findall(r'<path[^>]* d="([^"]+)"', svg)) or re.search(r' d="([^"]+)"', svg).group(1)
        out.append(f'export const {comp}Icon{label} = icon("{d}");')
        folder = f"{XC}/nav-{name}{suffix}.imageset"; os.makedirs(folder, exist_ok=True)
        open(f"{folder}/nav-{name}{suffix}.svg", "w").write(f'<svg xmlns="http://www.w3.org/2000/svg" width="27" height="27" viewBox="0 0 256 256"><path fill="#000" d="{d}"/></svg>')
open("src/app/components/mobile/tabIcons.tsx", "w").write("\n".join(out) + "\n")
