// node design/logo-v2/build.js -> logo-a/b/c.svg (icon), logo-*-mark.svg (no background), index.html
const fs=require('fs'),path=require('path'),D=__dirname;
const RED='#E60000',YEL='#FFCC00';
const ring=(d,n=12)=>Array.from({length:n},(_,i)=>`<path transform="rotate(${i*360/n})" d="${d}"/>`).join('');
// petal from radius a to b, half-width w, widest slightly outside the middle
const petal=(a,b,w)=>{const m=a+(b-a)*.52,k=(b-a)*.27;return `M0 ${-a}C${w*.62} ${-a} ${w} ${-(m-k)} ${w} ${-m}C${w} ${-(m+k)} ${w*.34} ${-(b-14)} 0 ${-b}C${-w*.34} ${-(b-14)} ${-w} ${-(m+k)} ${-w} ${-m}C${-w} ${-(m-k)} ${-w*.62} ${-a} 0 ${-a}Z`};
// tunduk: crossed sets of lines, outer ones bowed
const tunduk=(R,s,o,mid=true)=>{const e=R+s,v=`${mid?`M0 ${-e}V${e}`:''}M${-o*.8} ${-e}Q${-o*1.3} 0 ${-o*.8} ${e}M${o*.8} ${-e}Q${o*1.3} 0 ${o*.8} ${e}`;return `<g fill="none" stroke-width="${s}"><path d="${v}"/><path transform="rotate(90)" d="${v}"/></g>`};
// the lines are cut out with a mask, so the mark works on any background
const cut=(id,R,t)=>`<mask id="${id}" maskUnits="userSpaceOnUse" x="-512" y="-512" width="1024" height="1024"><circle r="${R}" fill="#fff"/><g stroke="#000">${t}</g></mask><circle r="${R}" mask="url(#${id})"/>`;
const marks={
 a:id=>ring('M0 -200C40 -200 64 -252 64 -304C64 -362 30 -412 0 -440C-30 -412 -64 -362 -64 -304C-64 -252 -40 -200 0 -200Z')+cut(id,176,tunduk(176,22,50)),
 b:id=>ring('M-74 -311Q0 -329 74 -311Q30 -372 0 -446Q-30 -372 -74 -311Z')+cut(id,288,tunduk(288,36,88)),
 c:id=>`<mask id="${id}" maskUnits="userSpaceOnUse" x="-512" y="-512" width="1024" height="1024"><rect x="-512" y="-512" width="1024" height="1024" fill="#fff"/><g transform="translate(0 -82)" fill="#000">${ring(petal(122,268,42))}<circle r="102"/><g stroke="#fff">${tunduk(102,18,24,false)}</g></g></mask><path mask="url(#${id})" d="M0 438C-34 438 -58 408 -86 372C-190 240 -326 112 -326 -82A326 326 0 0 1 326 -82C326 112 190 240 86 372C58 408 34 438 0 438Z"/>`};
let n=0;
const svg=(k,{bg=RED,fg=YEL,round=0}={})=>`<svg xmlns="http://www.w3.org/2000/svg" viewBox="-512 -512 1024 1024" role="img" aria-label="EKBKG">${bg?`<rect x="-512" y="-512" width="1024" height="1024" rx="${round}" fill="${bg}"/>`:''}<g fill="${fg}">${marks[k](k+n++)}</g></svg>`;
for(const k of 'abc'){fs.writeFileSync(path.join(D,`logo-${k}.svg`),svg(k));fs.writeFileSync(path.join(D,`logo-${k}-mark.svg`),svg(k,{bg:null}));}
const old='data:image/png;base64,'+fs.readFileSync(path.join(D,'../../android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png')).toString('base64');
const info={
 a:['А. Точный подсолнух','Тот же знак, но начисто: 12 одинаковых лепестков, линии тундука толще и слегка изогнуты, как на флаге. Узнают все, кто уже поставил приложение.'],
 b:['Б. Большой тундук','Тундук стал главным, лепестки превратились в короткие лучи солнца. Линии здесь самые толстые из трёх вариантов.'],
 c:['В. Метка на карте','Подсолнух внутри геометки: сразу видно, что это местные объявления. Самое заметное отличие от нынешнего лого.']};
const sizes=f=>`<div class="sizes">${[96,48,29].map(s=>`<figure><div style="width:${s}px;height:${s}px">${f()}</div><figcaption>${s} px</figcaption></figure>`).join('')}</div>`;
const card=k=>`<article><div class="hero">${svg(k,{round:230})}</div><h2>${info[k][0]}</h2><p>${info[k][1]}</p>${sizes(()=>svg(k,{round:230}))}
<div class="uses"><div class="red">${svg(k,{bg:null})}<b>EKBKG</b></div><div class="white">${svg(k,{bg:null,fg:RED})}<b>EKBKG</b></div><div class="black">${svg(k,{bg:null,fg:'#fff'})}<b>EKBKG</b></div></div></article>`;
fs.writeFileSync(path.join(D,'index.html'),`<!DOCTYPE html><html lang="ru"><head><meta charset="utf-8"><title>Лого EKBKG: 3 варианта</title><meta name="claude:search" content="Three redesign options for the EKBKG app logo, a yellow sunflower with a Kyrgyz tunduk on red. Shows each as an app icon, at small sizes and on red, white and black, next to the current logo."><meta name="viewport" content="width=device-width,initial-scale=1"><style>
*{box-sizing:border-box;min-width:0}body{margin:0;background:#fff;color:#1a0d0d;color-scheme:light;font:16px/1.5 "Segoe UI",system-ui,-apple-system,Roboto,sans-serif}
svg,img{display:block;width:100%;height:100%}h1,h2,p,figure{margin:0}
header{background:${YEL}}.in{max-width:1240px;margin:auto;padding:28px 24px;display:flex;flex-wrap:wrap;gap:20px 32px;align-items:center}
.now{width:112px;height:112px;border-radius:25px;overflow:hidden}.txt{flex:1 1 300px}h1{font-size:36px;line-height:1.1;margin-bottom:8px}.txt p{max-width:62ch}
main{max-width:1240px;margin:auto;padding:36px 24px 48px;display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,290px),1fr));gap:48px 36px}
article{display:grid;grid-template-rows:subgrid;grid-row:span 5;gap:18px}.hero{max-width:380px;width:100%;aspect-ratio:1}h2{font-size:24px;line-height:1.2}
.sizes{display:flex;gap:22px;align-items:flex-end}figcaption{font-size:13px;margin-top:6px;white-space:nowrap}
.uses>div{display:flex;align-items:center;gap:14px;padding:14px 18px;font-size:28px}.uses svg{width:60px;height:60px;flex:none}.uses{border:1px solid #ddd;border-radius:14px;overflow:hidden;align-self:start}
.red{background:${RED};color:${YEL}}.white{color:${RED}}.black{background:#111;color:#fff}
</style></head><body><header><div class="in"><div class="now"><img src="${old}" alt="Текущее лого"></div><div class="txt"><h1>Лого EKBKG: 3 варианта</h1><p>Здесь текущее лого. Лепестки у него неровные, а тонкие линии тундука слипаются на экране телефона. Цвета в новых вариантах прежние: красный и жёлтый.</p></div>${sizes(()=>`<img style="border-radius:22%" src="${old}" alt="">`)}</div></header><main>${[...'abc'].map(card).join('')}</main></body></html>`);
