// Make Pascal draw door panels inset when their depth is negative, as the local editor was patched to.
// Stock 1.0.6 takes the absolute value, so they come out raised. Depths >= 0 are unchanged.
// Runs as an init container; the results are mounted over the originals. Fails if Pascal changed.
const { readFileSync, writeFileSync } = require('node:fs')
const chunks = '/app/apps/editor/.next/static/chunks'

const patches = [
  {
    file: '3qnn2y9r7sv-s.js', // door geometry
    from: String.raw`"panel"===i.type){n="panel";let r=h-c/2,u=h+c/2,A=x&&t?na(r,u,d,l,Q):null;A&&t?t(tN,A,s):e(tN,c,a,s,h,o,0);let p=c-2*i.panelInset,f=a-2*i.panelInset;if(p>.01&&f>.01){let n=.002>Math.abs(i.panelDepth)?.005:Math.abs(i.panelDepth),a=s/2+n/2,r=h-p/2,c=h+p/2,u=l-i.panelInset,A=d+i.panelInset,g=x&&t?na(r,c,A,u,Q):null;g&&t?t(tN,g,n):(e(tN,p,f,n,h,o,a),e(tN,p,f,n,h,o,-a))}}`,
    to: String.raw`"panel"===i.type){n="panel";let r=h-c/2,u=h+c/2,A=x&&t?na(r,u,d,l,Q):null,p=c-2*i.panelInset,f=a-2*i.panelInset,V=p>.01&&f>.01;if(V&&i.panelDepth<0){let R2=Math.min(Math.max(-i.panelDepth,.002),.4*s),T2=s-2*R2,I2=i.panelInset,g=A&&t?na(h-p/2,h+p/2,d+I2,l-I2,Q):null;if(g){A.holes.push(ni(g));t(tN,A,s);t(tN,g,T2)}else{e(tN,c,I2,s,h,l-I2/2,0);e(tN,c,I2,s,h,d+I2/2,0);e(tN,I2,a-2*I2,s,h-c/2+I2/2,o,0);e(tN,I2,a-2*I2,s,h+c/2-I2/2,o,0);e(tN,p,f,T2,h,o,0)}}else{A&&t?t(tN,A,s):e(tN,c,a,s,h,o,0);if(V){let n=.002>Math.abs(i.panelDepth)?.005:Math.abs(i.panelDepth),a2=s/2+n/2,g=x&&t?na(h-p/2,h+p/2,d+i.panelInset,l-i.panelInset,Q):null;g&&t?t(tN,g,n):(e(tN,p,f,n,h,o,a2),e(tN,p,f,n,h,o,-a2))}}}`,
  },
  {
    file: '0t-rwijwlii3_.js', // the door panel's Depth input stopped at 0
    from: String.raw`{label:"Depth",max:.1,min:0,onChange:e=>{W({segments:I.segments.map((a,t)=>t===n?{...a,panelDepth:e}:a)})}`,
    to: String.raw`{label:"Depth",max:.1,min:-.1,onChange:e=>{W({segments:I.segments.map((a,t)=>t===n?{...a,panelDepth:e}:a)})}`,
  },
]

for (const { file, from, to } of patches) {
  const parts = readFileSync(`${chunks}/${file}`, 'utf8').split(from)
  if (parts.length !== 2) throw new Error(`${file}: expected the original code once, found ${parts.length - 1}`)
  writeFileSync(`/patched/${file}`, parts.join(to))
  console.log('patched', file)
}
