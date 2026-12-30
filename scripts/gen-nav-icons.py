"""Iconos de la barra: una familia propia. Contorno de 1,9 y, elegidos, macizos con el dibujo calado."""
from svgpathtools import parse_path
from shapely.geometry import LineString, Polygon, Point
from shapely.ops import unary_union
import json
def pts(d,n=60):
    out=[]
    for seg in parse_path(d):
        k=1 if type(seg).__name__=='Line' else n//4
        out+=[(seg.point(i/k).real,seg.point(i/k).imag) for i in range(k)]
    e=parse_path(d)[-1].end; out.append((e.real,e.imag)); return out
def line(d,w): return LineString(pts(d)).buffer(w/2,quad_segs=12)
def area(d): return Polygon(pts(d)).buffer(0)
def ring(d,w):
    p=pts(d); return LineString(p+[p[0],p[1]] if p[0]!=p[-1] else p+[p[1]]).buffer(w/2,quad_segs=12)
def rr(x,y,w,h,r): return f"M{x+r} {y}H{x+w-r}A{r} {r} 0 0 1 {x+w} {y+r}V{y+h-r}A{r} {r} 0 0 1 {x+w-r} {y+h}H{x+r}A{r} {r} 0 0 1 {x} {y+h-r}V{y+r}A{r} {r} 0 0 1 {x+r} {y}Z"
W=1.9
home="M3.9 11.1C3.9 10.1 4.3 9.2 5.1 8.6L10.1 4.4A3 3 0 0 1 13.9 4.4L18.9 8.6C19.7 9.2 20.1 10.1 20.1 11.1V16.7A3.6 3.6 0 0 1 16.5 20.3H7.5A3.6 3.6 0 0 1 3.9 16.7Z"
smile="M9.6 15.6H14.4"
pl,pr=rr(5.3,5.6,4.2,12.8,1.9),rr(14.5,5.6,4.2,12.8,1.9)
box=rr(3.7,3.7,16.6,16.6,4.9)
trend="M7.8 14.2L10.6 11.2L13 13.3L16.3 9.4"
apple="M12 8.1C10.7 7 9.1 6.7 7.6 7.3C5.2 8.2 4.1 10.7 4.5 13.6C5 17.2 7.2 20.5 9.4 20.5C10.4 20.5 11 20 12 20C13 20 13.6 20.5 14.6 20.5C16.8 20.5 19 17.2 19.5 13.6C19.9 10.7 18.8 8.2 16.4 7.3C14.9 6.7 13.3 7 12 8.1Z"
leaf="M12 7.6C11.9 5.3 13.1 3.6 15.3 3.2"
shine="M8 12.2C8 11.2 8.5 10.5 9.3 10.2"
bar=line("M9.5 12H14.5",W); ends=unary_union([line("M2.5 10.2V13.8",W),line("M21.5 10.2V13.8",W)])
I={
 'hoy':(unary_union([ring(home,W),line(smile,W)]), area(home).buffer(W/2).difference(line(smile,2.0))),
 'entreno':(unary_union([ring(pl,W),ring(pr,W),bar,ends]), unary_union([area(pl).buffer(W/2),area(pr).buffer(W/2),line("M9.5 12H14.5",2.6),ends])),
 'progreso':(unary_union([ring(box,W),line(trend,W)]), area(box).buffer(W/2).difference(line(trend,2.1))),
 'nutricion':(unary_union([ring(apple,W),line(leaf,W)]), unary_union([area(apple).buffer(W/2).buffer(0),line(leaf,W)])),
}
def path(g):
    gs=getattr(g,'geoms',[g]); o=''
    for p in gs:
        for r in [p.exterior,*p.interiors]:
            c=list(r.simplify(.012).coords)[:-1]
            o+='M'+'L'.join(f'{x:.2f} {y:.2f}' for x,y in c)+'Z'
    return o
out={k:[path(a),path(b)] for k,(a,b) in I.items()}
json.dump(out,open('nav-icons.json','w'))  # {nombre: [contorno, macizo]}: se copian a tabIcons.tsx y a los nav-*.svg
