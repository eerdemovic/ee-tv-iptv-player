// Eski televizyon motoru uyumluluğu. Çalıştırma: ESKI=<klasör> node tests/eski.js (motor: node tests/eski-motor.js <klasör>)
const fs=require('fs'),path=require('path');const {ROOT,ok,finish,startServer,browser,until,sleep}=require('./lib');
(async()=>{
  // 1) Kaynak denetimi: Chrome 83'te bulunmayan işlevler korumasız kullanılmasın
  const src=fs.readFileSync(path.join(ROOT,'index.html'),'utf8').replace(/<script>window\.I18N=[\s\S]*?<\/script>/,''),css=(src.match(/<style>([\s\S]*?)<\/style>/)||[])[1]||'',js=src.replace(css,'');
  for(const [ad,re] of [['replaceChildren',/\.replaceChildren\(/],['replaceAll',/\.replaceAll\(/],[':is() / :where() seçici',/['"`][^'"`\n]*:(is|where)\(/],['.at()',/\]\.at\(|\w\.at\(-/],['mantıksal atama',/(\|\||&&|\?\?)=[^=]/],['structuredClone',/structuredClone\(/],['Object.hasOwn',/hasOwn\(/],['Promise.any',/Promise\.any\(/],['findLast',/\.findLast/],['randomUUID',/randomUUID/]])ok(!re.test(js),'kaynakta eski motorda olmayan işlev yok: '+ad,(js.match(re)||[''])[0]);
  ok(!/(^|[;{])inset:/m.test(css),'stilde "inset" kısaltması yok');ok(!/[^{}]*,[^{}]*:(focus-visible|has\()[^{}]*\{|[^{}]*:(focus-visible|has\()[^{}]*,[^{}]*\{/.test(css.replace(/@supports[^{]*\{/g,'')),'yeni seçiciler başka seçicilerle aynı kuralda değil');
  const srv=await startServer(),b=await browser();
  try{
    for(const [ad,W,H,tv] of [['TV',1280,720,true],['telefon',390,844,false]]){
      const c=await b.newContext({locale:'tr-TR',viewport:{width:W,height:H},hasTouch:!tv,isMobile:!tv}),p=await c.newPage(),errs=[];p.on('pageerror',e=>errs.push(e.message));if(tv)await p.addInitScript(()=>{window.AndroidBridge={isTv:()=>true}});
      await p.goto(srv.url);await until(p,()=>typeof play=='function'&&!document.querySelector('#intro'));
      if(tv&&process.env.ESKI)ok(await p.evaluate(()=>+/Chrome\/(\d+)/.exec(navigator.userAgent)[1]<=83&&!!document.querySelector('#gapfix')),'eski motor kullanılıyor, boşluk düzeltmesi devrede');
      if(tv&&!process.env.ESKI)ok(await p.evaluate(()=>!document.querySelector('#gapfix')),'yeni motorda boşluk düzeltmesi devreye girmiyor');
      await p.evaluate(async u=>{let m='#EXTM3U\n';for(let i=0;i<40;i++)m+=`#EXTINF:-1 group-title="Grup ${i%4}",Kanal ${i}\n${u}fx/hls/ok.m3u8?k=${i}\n#EXTINF:-1 group-title="Filmler ${i%4}",Film ${i} (2020)\n${u}fx/vod.mp4?f=${i}\n`;document.querySelectorAll('dialog[open]').forEach(d=>d.close());await ingest({text:m},'D');goPage('movie')},srv.url);
      await until(p,()=>document.querySelector('#v-movie .cd .ps')&&document.querySelectorAll('.hb button').length>1);await sleep(500);
      const r=await p.evaluate(()=>{const q=x=>document.querySelector(x).getBoundingClientRect(),a=q('#v-movie .cd .ps'),h=[...document.querySelectorAll('#v-movie .hb button')].filter(x=>x.offsetParent).map(x=>x.getBoundingClientRect());return{o:a.height/a.width,h:a.height,g:Math.max(h[1].left-h[0].right,h[1].top-h[0].bottom)}});
      ok(Math.abs(r.o-1.5)<.02&&r.h>80,ad+': film afişleri tam boyda',JSON.stringify(r));ok(r.g>=4,ad+': düğmeler birbirine yapışmıyor',r.g+'');
      await p.evaluate(()=>document.querySelector('#v-movie .cd').click());await sleep(700);const d=await p.evaluate(()=>{const e=document.querySelector('#det'),r=e.getBoundingClientRect(),i=e.querySelector('.dpo').getBoundingClientRect();return{a:e.open,t:r.top,b:innerHeight-r.bottom,h:r.height,i:i.height}});
      ok(d.a&&d.h>300&&d.t>=0&&d.b>=-1&&d.i>60&&(!tv||Math.abs(d.t-d.b)<4),ad+': detay sayfası dolu ve ekranın içinde',JSON.stringify(d));await p.evaluate(()=>document.querySelector('#det').close());
      if(tv){await p.evaluate(()=>{openDlg('main');pushPg('other');pushPg('buf')});await sleep(200);ok(await p.evaluate(()=>document.activeElement.id=='perfM'),'ayar sayfası ilk seçeneğe odaklanıyor');
        await p.keyboard.press('Enter');await sleep(350);await p.keyboard.press('ArrowDown');await sleep(120);const s=await p.evaluate(()=>({a:SD.open,i:SD.contains(document.activeElement)}));await p.keyboard.press('Enter');await sleep(150);
        ok(s.a&&s.i&&await p.evaluate(()=>S.perf=='high'&&!SD.open),'TAMAM listeyi açıyor, aşağı tuşu listenin içinde kalıyor, seçim uygulanıyor',JSON.stringify(s))}
      ok(!errs.length,ad+': sayfa hatası yok',errs.join('|'));await c.close()}
  }catch(e){ok(false,'beklenmeyen hata',e.message)}
  await b.close();srv.close();finish('eski');
})();
