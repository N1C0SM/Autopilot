import fs from "node:fs";
import gifuct from "gifuct-js";
const dir = "/private/var/folders/g1/k4_0gc053kl_rgwkl7xrc31w0000gp/T/opencode/video";
for (const name of ["sample","0014-r7cT9YD","0015-vrhHa6D","0018-7HcfMBP","0020-xAySMB0"]) {
  const buf = fs.readFileSync(`${dir}/${name}.gif`);
  const gif = gifuct.parseGIF(new Uint8Array(buf).buffer.slice(0));
  const frames = gifuct.decompressFrames(gif, true);
  const w = gif.lsd.width, h = gif.lsd.height;
  const canvas = new Uint8ClampedArray(w*h*4);
  const out = [];
  for (const f of frames) {
    const { left, top, width, height } = f.dims;
    const before = f.disposalType === 3 ? canvas.slice() : null;
    for (let y = 0; y < height; y++) for (let x = 0; x < width; x++) {
      const s = (y*width+x)*4, d = ((top+y)*w+left+x)*4;
      if (f.patch[s+3] === 0) continue;
      canvas[d]=f.patch[s]; canvas[d+1]=f.patch[s+1]; canvas[d+2]=f.patch[s+2]; canvas[d+3]=255;
    }
    out.push(canvas.slice());
    if (f.disposalType === 2) for (let y = 0; y < height; y++) canvas.fill(0, ((top+y)*w+left)*4, ((top+y)*w+left+width)*4);
    else if (before) canvas.set(before);
  }
  const flat = out.map(c => { const o = new Float32Array(w*h*3); for (let i=0;i<w*h;i++){const p=i*4; const a=c[p+3]/255; for(let k=0;k<3;k++) o[i*3+k]=c[p+k]*a+255*(1-a);} return o; });
  const A = flat[0];
  let mi = 1, best = -1;
  for (let i=1;i<flat.length;i++){ let s=0; for(let j=0;j<A.length;j++) s+=Math.abs(flat[i][j]-A[j]); if (s>best){best=s;mi=i;} }
  const B = flat[mi];
  const d = new Float32Array(A.length); let dd=0;
  for (let j=0;j<A.length;j++){ d[j]=B[j]-A[j]; dd+=d[j]*d[j]; }
  const res = flat.map((M) => {
    let num=0; for (let j=0;j<A.length;j++) num += (M[j]-A[j])*d[j];
    const t = dd ? Math.max(0,Math.min(1,num/dd)) : 0;
    let e=0; for (let j=0;j<A.length;j++){ const v=M[j]-(A[j]+t*d[j]); e+=v*v; }
    return { t: +t.toFixed(3), rms: +Math.sqrt(e/A.length).toFixed(2) };
  });
  console.log(name, "maxframe", mi+1, res.map(r=>`${r.t}/${r.rms}`).join(" "));
}
