// Original in-app sunflower (assets/images/logo.svg geometry, unchanged) on red.
const fs=require('fs'),path=require('path'),D=__dirname;
const petals=Array.from({length:12},(_,i)=>`<path transform="rotate(${i*30}) translate(0 -37)" d="M0 -15C7.6 -9.8 7.6 9.8 0 15C-7.6 9.8 -7.6 -9.8 0 -15Z"/>`).join('');
// viewBox 128: flower takes 81% of the icon width
const svg=r=>`<svg xmlns="http://www.w3.org/2000/svg" viewBox="-64 -64 128 128" role="img" aria-label="EKBKG"><rect x="-64" y="-64" width="128" height="128" rx="${r}" fill="#E60000"/><g fill="#FFCC00">${petals}<circle r="18"/></g></svg>`;
fs.writeFileSync(path.join(D,'logo.svg'),svg(0));
fs.writeFileSync(path.join(D,'index.html'),`<!DOCTYPE html><html lang="ru"><head><meta charset="utf-8"><title>Лого EKBKG</title><meta name="viewport" content="width=device-width,initial-scale=1"><style>
*{box-sizing:border-box}body{margin:0;min-height:100vh;display:flex;flex-direction:column;align-items:center;justify-content:center;gap:36px;padding:24px;background:#fff;color:#1a0d0d;font:16px/1.4 "Segoe UI",system-ui,sans-serif}
svg{display:block;width:100%}.big{width:min(420px,100%)}.row{display:flex;gap:28px;align-items:flex-end}figure{margin:0}figcaption{font-size:13px;margin-top:6px}
</style></head><body><div class="big">${svg(29)}</div><div class="row">${[96,48,29].map(s=>`<figure><div style="width:${s}px">${svg(29)}</div><figcaption>${s} px</figcaption></figure>`).join('')}</div></body></html>`);
