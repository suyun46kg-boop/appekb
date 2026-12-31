// Original sunflower vs. improved: petals 15% wider, rounded tips, flower 7% smaller.
const fs=require('fs'),path=require('path'),D=__dirname;
const ring=d=>Array.from({length:12},(_,i)=>`<path transform="rotate(${i*30}) translate(0 -37)" d="${d}"/>`).join('');
const orig=ring('M0 -15C7.6 -9.8 7.6 9.8 0 15C-7.6 9.8 -7.6 -9.8 0 -15Z')+'<circle r="18"/>';
// a round-joined stroke of 2.4 rounds the tips; the path is inset by 1.2 so the length stays 30
// half-width: 7.13*.75+1.2 = 6.55 = 5.7*1.15
const plus=`<g transform="scale(.93)"><g stroke="#FFCC00" stroke-width="2.4" stroke-linejoin="round">${ring('M0 -13.8C7.13 -9 7.13 9 0 13.8C-7.13 9 -7.13 -9 0 -13.8Z')}</g><circle r="18"/></g>`;
const svg=(m,r)=>`<svg xmlns="http://www.w3.org/2000/svg" viewBox="-64 -64 128 128" role="img" aria-label="EKBKG"><rect x="-64" y="-64" width="128" height="128" rx="${r}" fill="#E60000"/><g fill="#FFCC00">${m}</g></svg>`;
fs.writeFileSync(path.join(D,'logo.svg'),svg(plus,0));
const col=(t,p,m)=>`<section><div class="big">${svg(m,29)}</div><h2>${t}</h2><p>${p}</p><div class="row">${[96,48,29].map(s=>`<figure><div style="width:${s}px">${svg(m,29)}</div><figcaption>${s} px</figcaption></figure>`).join('')}<figure><div style="width:96px">${svg(m,64)}</div><figcaption>Круг Android</figcaption></figure></div></section>`;
fs.writeFileSync(path.join(D,'index.html'),`<!DOCTYPE html><html lang="ru"><head><meta charset="utf-8"><title>Лого EKBKG: оригинал и улучшенный</title><meta name="viewport" content="width=device-width,initial-scale=1"><style>
*{box-sizing:border-box;min-width:0}body{margin:0;background:#fff;color:#1a0d0d;font:16px/1.5 "Segoe UI",system-ui,sans-serif}
main{max-width:960px;margin:auto;padding:36px 24px;display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,320px),1fr));gap:48px}
svg{display:block;width:100%}.big{max-width:400px}h2{font-size:26px;margin:20px 0 4px}p{margin:0 0 20px}.row{display:flex;flex-wrap:wrap;gap:20px;align-items:flex-end}figure{margin:0}figcaption{font-size:13px;margin-top:6px}
</style></head><body><main>${col('Оригинал','Подсолнух с первого экрана, без изменений.',orig)}${col('Улучшенный','Лепестки шире на 15%, кончики скруглены, цветок меньше на 7%.',plus)}</main></body></html>`);
