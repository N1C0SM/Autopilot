import { useEffect, useRef, useState } from "react";
import { PANTHER_GLSL, pantherMove, type Rig } from "@/shared/lib/pantherRig";

const FRAGMENT = `precision highp float;
varying vec2 at; uniform sampler2D art; uniform vec2 u_size;
uniform vec4 u_eyes; uniform vec4 u_mouth; uniform vec4 u_neck; uniform vec4 u_head; uniform vec4 u_hand; uniform vec4 u_tail; uniform vec4 u_pivots; uniform vec4 u_move;
#define PIXEL(p) texture2D(art, p)
${PANTHER_GLSL}
void main() { gl_FragColor = panther(at); }`;
const VERTEX = "attribute vec2 p; varying vec2 at; void main() { at = p * 0.5 + 0.5; gl_Position = vec4(p, 0.0, 1.0); }";

/** La pantera en movimiento (WebGL). Si el navegador no puede, avisa con `onFail` y queda la imagen. */
export default function LivePanther({ src, rig, talking, onFail }: { src: string; rig: Rig; talking: boolean; onFail: () => void }) {
  const canvas = useRef<HTMLCanvasElement>(null);
  const speaking = useRef(talking);
  const [ready, setReady] = useState(false);
  useEffect(() => { speaking.current = talking; }, [talking]);
  useEffect(() => {
    const el = canvas.current;
    const gl = el?.getContext("webgl", { premultipliedAlpha: true, alpha: true });
    if (!el || !gl) { onFail(); return; }
    let frame = 0;
    let gone = false;
    const art = new Image();
    art.onload = () => {
      if (gone) return;
      const [w, h] = rig.size;
      // Margen alrededor para que la mano y las orejas no se corten al moverse.
      const sheet = document.createElement("canvas");
      sheet.width = w + 80; sheet.height = h + 40;
      sheet.getContext("2d")?.drawImage(art, 40, 40, w, h);
      const program = gl.createProgram();
      for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]] as const) {
        const shader = gl.createShader(type);
        if (!shader) { onFail(); return; }
        gl.shaderSource(shader, source); gl.compileShader(shader); gl.attachShader(program, shader);
      }
      gl.linkProgram(program);
      if (!gl.getProgramParameter(program, gl.LINK_STATUS)) { onFail(); return; }
      gl.useProgram(program);
      gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
      gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
      const corner = gl.getAttribLocation(program, "p");
      gl.enableVertexAttribArray(corner); gl.vertexAttribPointer(corner, 2, gl.FLOAT, false, 0, 0);
      gl.pixelStorei(gl.UNPACK_FLIP_Y_WEBGL, true); gl.pixelStorei(gl.UNPACK_PREMULTIPLY_ALPHA_WEBGL, true);
      gl.bindTexture(gl.TEXTURE_2D, gl.createTexture());
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGBA, gl.RGBA, gl.UNSIGNED_BYTE, sheet);
      for (const [key, value] of [[gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE], [gl.TEXTURE_MIN_FILTER, gl.LINEAR]]) gl.texParameteri(gl.TEXTURE_2D, key, value);
      const at = (name: string) => gl.getUniformLocation(program, name);
      gl.uniform2fv(at("u_size"), rig.size);
      for (const key of ["eyes", "mouth", "head", "hand", "tail", "pivots"] as const) gl.uniform4fv(at(`u_${key}`), rig[key]);
      const neck = at("u_neck"), move = at("u_move");
      gl.viewport(0, 0, el.width, el.height);
      let talk = 0;
      const draw = (ms: number) => {
        talk += ((speaking.current ? 1 : 0) - talk) * 0.22;
        const m = pantherMove(rig, ms / 1000, talk);
        gl.uniform4f(neck, rig.neck[0], rig.neck[1], rig.neck[2], m.blink);
        gl.uniform4f(move, m.shut, m.head, m.hand, m.tail);
        gl.clear(gl.COLOR_BUFFER_BIT);
        gl.drawArrays(gl.TRIANGLES, 0, 3);
        frame = requestAnimationFrame(draw);
      };
      frame = requestAnimationFrame(draw);
      setReady(true);
    };
    art.onerror = onFail;
    art.src = src;
    return () => { gone = true; cancelAnimationFrame(frame); };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [src, rig]);
  return <canvas ref={canvas} width={rig.size[0] + 80} height={rig.size[1] + 40} className="max-h-full max-w-full object-contain" style={{ opacity: ready ? 1 : 0 }} />;
}
