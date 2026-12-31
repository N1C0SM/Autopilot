"""Fotos de perfil que se ganan con un logro: una pose de las mascotas sobre un fondo liso, en web y app.
   python3 scripts/gen-faces.py"""
import json, os
from PIL import Image
ROOT = os.path.join(os.path.dirname(__file__), "..")
OLIVE, BLACK, CREAM = (155, 170, 102), (18, 17, 14), (245, 241, 232)
# id: pose, fondo, y el cuadrado que se ve de la pose (centro x, arriba, lado), en partes de su ancho.
FACES = {
    "rugido": ("pantera-anima", CREAM, .58, -.06, .74),
    "salto": ("tortuga-salta", OLIVE, .5, -.04, 1.06),
    "press": ("tortuga-press-arriba", CREAM, .33, -.02, .72),
    "selfie": ("tortuga-selfie", BLACK, .47, -.06, 1.0),
}
for name, (pose, ground, cx, top, side) in FACES.items():
    art = Image.open(f"{ROOT}/src/shared/assets/mascotas/{pose}.webp").convert("RGBA")
    w = art.width; s = int(side * w); x = int(cx * w - s / 2); y = int(top * w)
    face = Image.new("RGBA", (s, s), ground + (255,))
    face.alpha_composite(art.crop((max(x, 0), max(y, 0), min(x + s, w), min(y + s, art.height))), (max(-x, 0), max(-y, 0)))
    face = face.convert("RGB").resize((512, 512), Image.LANCZOS)
    asset = f"{ROOT}/native/Autopilot/Assets.xcassets/cara-{name}.imageset"; os.makedirs(asset, exist_ok=True)
    face.save(f"{asset}/cara-{name}.jpg", quality=90); face.save(f"{ROOT}/src/shared/assets/avatares/{name}.jpg", quality=88)
    json.dump({"images": [{"filename": f"cara-{name}.jpg", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}, open(f"{asset}/Contents.json", "w"), indent=1)
