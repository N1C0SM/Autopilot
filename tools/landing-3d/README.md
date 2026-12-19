# Modelo 3D de la landing

Malla humana base, esqueleto y pesos de MakeHuman (licencia CC0, uso comercial libre): https://github.com/makehumancommunity/makehuman
Rig con IK, animación y render en Blender (bpy 5.3, Cycles + OpenImageDenoise).

    pip install bpy
    python3 mask.py          # máscara dorada (pectoral, deltoides, tríceps) -> gold.npy
    FRAMES=$(seq -s, 0 35) RES=960x640 SAMPLES=24 python3 build.py -- salida/
    ffmpeg -framerate 18 -i salida/%03d.png -c:v libx264 -pix_fmt yuv420p bench-press-3d.mp4

Rutas a MakeHuman y gold.npy están al principio de cada script.
