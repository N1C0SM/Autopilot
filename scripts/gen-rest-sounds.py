"""Sonidos del final del descanso, hechos aquí (sin derechos de nadie): web (src/shared/assets/sonidos) y app (rest-*.dataset).
   python3 scripts/gen-rest-sounds.py"""
import json, math, os, struct, wave
R = 44100
ROOT = os.path.join(os.path.dirname(__file__), "..")

def tone(buf, start, dur, partials, decay, attack=0.004, vibrato=0.0, rate=0.0):
    i0, phases = int(start * R), [0.0] * len(partials)
    for i in range(int(dur * R)):
        t = i / R
        env = min(1, t / attack) * math.exp(-t * decay) * min(1, (dur - t) / 0.02)
        wob = 1 + vibrato * math.sin(2 * math.pi * rate * t)
        s = 0
        for k, (f, a) in enumerate(partials):
            phases[k] += 2 * math.pi * f * wob / R
            s += a * math.sin(phases[k]) * math.exp(-t * decay * k * 0.35)
        if i0 + i < len(buf): buf[i0 + i] += s * env

def bell(f): return [(f, 1), (f * 2.0, .5), (f * 2.76, .32), (f * 5.4, .14)]
def make(name):
    if name == "campana":
        b = [0.0] * int(2.0 * R); tone(b, 0, 1.4, bell(880), 3.2); tone(b, .42, 1.55, bell(880), 3.0)
    elif name == "pitido":
        b = [0.0] * int(1.0 * R)
        for k in range(3): tone(b, k * .24, .13, [(1568, 1), (3136, .25)], 2)
        tone(b, .72, .26, [(2093, 1), (4186, .2)], 3)
    elif name == "gong":
        b = [0.0] * int(3.0 * R); tone(b, 0, 2.95, [(196, 1), (293, .7), (412, .5), (587, .35), (838, .2)], 1.5, .01, .002, 4)
    elif name == "silbato":
        b = [0.0] * int(1.1 * R)
        for s, d in ((0, .28), (.38, .65)): tone(b, s, d, [(2500, 1), (2620, .6)], .6, .012, .012, 32)
    elif name == "subida":
        b = [0.0] * int(1.5 * R)
        for k, f in enumerate((523.25, 659.25, 783.99, 1046.5)): tone(b, k * .13, .9, [(f, 1), (f * 2, .3), (f * 3, .12)], 4.5)
    else: b = [0.0] * int(1.0 * R)
    peak = max(map(abs, b)) or 1
    return [x / peak * .89 for x in b]

for name in ("campana", "pitido", "gong", "silbato", "subida", "silencio"):
    data = make(name); raw = b"".join(struct.pack("<h", int(x * 32767)) for x in data)
    asset = os.path.join(ROOT, f"native/Autopilot/Assets.xcassets/rest-{name}.dataset"); os.makedirs(asset, exist_ok=True)
    targets = [os.path.join(asset, f"rest-{name}.wav")]
    if name != "silencio":
        os.makedirs(os.path.join(ROOT, "src/shared/assets/sonidos"), exist_ok=True)
        targets.append(os.path.join(ROOT, f"src/shared/assets/sonidos/{name}.wav"))
    for path in targets:
        with wave.open(path, "wb") as w: w.setnchannels(1); w.setsampwidth(2); w.setframerate(R); w.writeframes(raw)
    json.dump({"data": [{"filename": f"rest-{name}.wav", "idiom": "universal"}], "info": {"author": "xcode", "version": 1}}, open(os.path.join(asset, "Contents.json"), "w"), indent=1)
