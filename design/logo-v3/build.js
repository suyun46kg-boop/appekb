// node design/logo-v3/build.js -> logo-a/b/c.svg (icon), logo-*-mark.svg (no background), index.html
const fs=require('fs'),path=require('path'),D=__dirname;
const RED='#E60000',YEL='#FFCC00';
const ring=(d,n=12)=>Array.from({length:n},(_,i)=>`<path transform="rotate(${i*360/n})" d="${d}"/>`).join('');
// the in-app petal (lib/components/ekbkg_logo.dart): pointed at both ends; c = distance, l = half-length, w = control width
const petal=(c,l,w)=>`M0 ${-c-l}C${w} ${-c-l*.653} ${w} ${-c+l*.653} 0 ${-c+l}C${-w} ${-c+l*.653} ${-w} ${-c-l*.653} 0 ${-c-l}Z`;
// tunduk: crossed sets of lines, outer ones bowed
const tunduk=(R,s,o,mid=true)=>{const e=R+s,v=`${mid?`M0 ${-e}V${e}`:''}M${-o*.8} ${-e}Q${-o*1.3} 0 ${-o*.8} ${e}M${o*.8} ${-e}Q${o*1.3} 0 ${o*.8} ${e}`;return `<g fill="none" stroke-width="${s}"><path d="${v}"/><path transform="rotate(90)" d="${v}"/></g>`};
// the lines are cut out with a mask, so the mark works on any background
const cut=(id,R,t)=>`<mask id="${id}" maskUnits="userSpaceOnUse" x="-512" y="-512" width="1024" height="1024"><circle r="${R}" fill="#fff"/><g stroke="#000">${t}</g></mask><circle r="${R}" mask="url(#${id})"/>`;
const marks={
 a:()=>ring(petal(306,126,88))+'<circle r="158"/>',
 b:(id,f2)=>`<g transform="rotate(15)" ${f2?`fill="${f2}"`:'opacity=".55"'}>${ring(petal(304,108,84))}</g>${ring(petal(306,132,80))}<circle r="152"/>`,
 c:id=>ring(petal(312,122,88))+cut(id,172,tunduk(172,26,36,false))};
const base={a:{},b:{f2:'#FF8A00'},c:{bg:YEL,fg:RED}};
let n=0;
const svg=(k,o={})=>{const{bg=RED,fg=YEL,round=0,f2}={...(o.fg||o.bg===null?{}:base[k]),...o};return `<svg xmlns="http://www.w3.org/2000/svg" viewBox="-512 -512 1024 1024" role="img" aria-label="EKBKG">${bg?`<rect x="-512" y="-512" width="1024" height="1024" rx="${round}" fill="${bg}"/>`:''}<g fill="${fg}">${marks[k](k+n++,f2)}</g></svg>`};
for(const k of 'abc'){fs.writeFileSync(path.join(D,`logo-${k}.svg`),svg(k));fs.writeFileSync(path.join(D,`logo-${k}-mark.svg`),svg(k,{bg:null}));}
const old='data:image/png;base64,'+fs.readFileSync(path.join(D,'../../android/app/src/main/res/drawable-nodpi/splash_logo_ekbkg.png')).toString('base64');
const info={
 a:['А. Чистый подсолнух','Тот же подсолнух на красном. Лепестки полнее, середина крупнее, пустоты между ними меньше, поэтому знак виден издалека.'],
 b:['Б. Пышный подсолнух','Между лепестками появился второй ряд, оранжевый. Цветок стал объёмнее и больше похож на настоящий.'],
 c:['В. Красный на жёлтом','Цвета наоборот, а в середине простой тундук из двух линий. Жёлтая иконка заметнее среди других на экране телефона.']};
const sizes=f=>`<div class="sizes">${[96,48,29].map(s=>`<figure><div style="width:${s}px;height:${s}px">${f()}</div><figcaption>${s} px</figcaption></figure>`).join('')}</div>`;
const card=k=>`<article><div class="hero">${svg(k,{round:230})}</div><h2>${info[k][0]}</h2><p>${info[k][1]}</p>${sizes(()=>svg(k,{round:230}))}
<div class="uses"><div class="red">${svg(k,{bg:null})}<b>EKBKG</b></div><div class="white">${svg(k,{bg:null,fg:RED})}<b>EKBKG</b></div><div class="black">${svg(k,{bg:null,fg:'#fff'})}<b>EKBKG</b></div></div></article>`;
fs.writeFileSync(path.join(D,'index.html'),`<!DOCTYPE html><html lang="ru"><head><meta charset="utf-8"><title>Лого EKBKG: 3 варианта</title><meta name="claude:search" content="Three redesign options for the EKBKG app logo, based on the yellow sunflower from its first screen. Shows each as an app icon, at small sizes and on red, white and black, next to the current logo."><meta name="viewport" content="width=device-width,initial-scale=1"><style>
*{box-sizing:border-box;min-width:0}body{margin:0;background:#fff;color:#1a0d0d;color-scheme:light;font:16px/1.5 "Segoe UI",system-ui,-apple-system,Roboto,sans-serif}
svg,img{display:block;width:100%;height:100%}h1,h2,p,figure{margin:0}
header{background:${YEL}}.in{max-width:1240px;margin:auto;padding:28px 24px;display:flex;flex-wrap:wrap;gap:20px 32px;align-items:center}
.now{width:112px;height:112px;border-radius:25px;overflow:hidden;background:#fff}.txt{flex:1 1 300px}h1{font-size:36px;line-height:1.1;margin-bottom:8px}.txt p{max-width:62ch}
main{max-width:1240px;margin:auto;padding:36px 24px 48px;display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,290px),1fr));gap:48px 36px}
article{display:grid;grid-template-rows:subgrid;grid-row:span 5;gap:18px}.hero{max-width:380px;width:100%;aspect-ratio:1}h2{font-size:24px;line-height:1.2}
.sizes{display:flex;gap:22px;align-items:flex-end}figcaption{font-size:13px;margin-top:6px;white-space:nowrap}
.uses>div{display:flex;align-items:center;gap:14px;padding:14px 18px;font-size:28px}.uses svg{width:60px;height:60px;flex:none}.uses{border:1px solid #ddd;border-radius:14px;overflow:hidden;align-self:start}
.red{background:${RED};color:${YEL}}.white{color:${RED}}.black{background:#111;color:#fff}
</style></head><body><header><div class="in"><div class="now"><img src="${old}" alt="Текущее лого"></div><div class="txt"><h1>Лого EKBKG: 3 варианта</h1><p>За основу взят подсолнух с первого экрана приложения. Сейчас лепестки у него тонкие, а на белом фоне жёлтый цвет бледный.</p></div>${sizes(()=>`<img style="border-radius:22%;background:#fff" src="${old}" alt="">`)}</div></header><main>${[...'abc'].map(card).join('')}</main></body></html>`);
