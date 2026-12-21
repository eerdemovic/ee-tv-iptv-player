// EE TV logosu ("Çift Kat"): bütün ikonların tek kaynağı. Çalıştırma: node marka/uret.js (playwright gerekir)
// SVG ana dosyaları yazar; index.html (favicon, açılış) ve proje.sh (Android, TV banner, Windows) içindeki kopyaları yeniler.
const fs=require('fs'),path=require('path'),R=path.join(__dirname,'..');
const ARKA='M12 10h46v12.5H24.5v7.75h10v12.5h-10v7.75h10V63H12z';           // arkadaki E: öndekinin payı kadar kesik
const ON='M39 33h46v12.5H51.5v7.75h26.8v12.5H51.5v7.75H85V86H39z';          // öndeki E
const C={on:'#4C8DFF',arka:'#8FB8FF',zemin:'#121C30',gece:'#0A1222',koyu:'#101623'};
const HARF='M0 0h31v9.5H9.5v9.75h18.49v9.5H9.5v9.75H31V48H0zM39 0h31v9.5H48.5v9.75h18.49v9.5H48.5v9.75H70V48H39zM88 0h38v9.5h-14.2V48h-9.6V9.5H88zM130 0h10.4l11.1 34.5L162.6 0H173l-16.4 48h-10.2z';
const sembol=(a,o)=>`<path fill="${a}" d="${ARKA}"/><path fill="${o}" d="${ON}"/>`;
const svg=(w,h,i)=>`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${w} ${h}">${i}</svg>\n`;
const karo=r=>`<rect width="96" height="96" rx="${r}" fill="${C.zemin}"/><g transform="translate(4.35 4.8) scale(.9)">${sembol(C.arka,C.on)}</g>`;
const yatay=(a,o,t)=>sembol(a,o)+`<path transform="translate(108 24)" fill="${t}" d="${HARF}"/>`;
const D={'sembol.svg':svg(96,96,sembol(C.arka,C.on)),'uygulama.svg':svg(96,96,karo(22)),'yatay-koyu-zemin.svg':svg(284,96,yatay(C.arka,C.on,'#ffffff')),'yatay-acik-zemin.svg':svg(284,96,yatay('#7FA9F2','#1F5FD6',C.koyu)),
  'tek-renk-koyu.svg':svg(96,96,sembol(C.koyu,C.koyu)),'tek-renk-acik.svg':svg(96,96,sembol('#ffffff','#ffffff'))};
const banner=svg(640,360,`<rect width="640" height="360" fill="${C.gece}"/><g transform="translate(107 108) scale(1.5)">${yatay(C.arka,C.on,'#ffffff')}</g>`);
// Android vektörleri (108 dp uyarlanabilir ikon; işaret, 66 dp güvenli alanın içinde kalır)
const vek=(a,o)=>`<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
    <group android:translateX="24.6" android:translateY="24.9" android:scaleX="0.606" android:scaleY="0.606">
        <path android:fillColor="${a}" android:pathData="${ARKA}"/>
        <path android:fillColor="${o}" android:pathData="${ON}"/>
    </group>
</vector>`;
const degis=(t,rx,y,ad)=>{const n=(t.match(new RegExp(rx.source,rx.flags+'g'))||[]).length;if(n!=1)throw new Error(ad+': beklenen 1, bulunan '+n);return t.replace(rx,()=>y)};
(async()=>{
  for(const k in D)fs.writeFileSync(path.join(__dirname,k),D[k]);
  const b=await require('playwright').chromium.launch(),p=await b.newPage();
  const png=async(s,w,h)=>{await p.setViewportSize({width:w,height:h});await p.setContent(`<style>*{margin:0}svg{display:block;width:${w}px;height:${h}px}</style>${s}`);return (await p.screenshot({omitBackground:true})).toString('base64')};
  const fav=await png(D['uygulama.svg'],128,128),win=await png(D['uygulama.svg'],512,512),ban=await png(banner,640,360);await b.close();
  const sar=x=>x.match(/.{1,76}/g).join('\n');
  let f=path.join(R,'index.html'),t=fs.readFileSync(f,'utf8');
  t=degis(t,/(?<=<link rel="icon" type="image\/png" href="data:image\/png;base64,)[^"]+/,fav,'favicon');
  t=degis(t,/<svg class="imk"[\s\S]*?<\/svg>/,`<svg class="imk" aria-hidden="true" xmlns="http://www.w3.org/2000/svg" viewBox="0 0 96 96">${karo(0)}</svg>`,'açılış');
  fs.writeFileSync(f,t);
  f=path.join(R,'proje.sh');t=fs.readFileSync(f,'utf8');
  const blok=(yol,ic,ad)=>{t=degis(t,new RegExp(`(?<=> ${yol.replace(/[.]/g,'\\.')} <<'EEOF'\\n)[\\s\\S]*?(?=\\nEEOF\\n)`),ic,ad)};
  blok('app/src/main/res/drawable/ic_fg.xml',vek(C.arka,C.on),'ic_fg');
  blok('app/src/main/res/drawable/ic_mono.xml',vek('#FFFFFFFF','#FFFFFFFF'),'ic_mono');
  blok('app/src/main/res/drawable-xhdpi/tv_banner.png',sar(ban),'banner');
  blok('desktop/build/icon.png',sar(win),'windows');
  fs.writeFileSync(f,t);console.log('Logo dosyaları yenilendi')})();
