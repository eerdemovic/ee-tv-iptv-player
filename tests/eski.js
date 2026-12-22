// Eski televizyon motoru uyumluluğu. Çalıştırma: ESKI=<klasör> node tests/eski.js (motor: node tests/eski-motor.js <klasör>)
const fs=require('fs'),path=require('path');const {ROOT,ok,finish,startServer,browser,until,sleep}=require('./lib');
(async()=>{
  // 1) Kaynak denetimi: Chrome 83'te bulunmayan işlevler korumasız kullanılmasın
  const src=fs.readFileSync(path.join(ROOT,'index.html'),'utf8').replace(/<script>window\.I18N=[\s\S]*?<\/script>/,''),css=(src.match(/<style>([\s\S]*?)<\/style>/)||[])[1]||'',js=src.replace(css,'');
  for(const [ad,re] of [['replaceChildren',/\.replaceChildren\(/],['replaceAll',/\.replaceAll\(/],[':is() / :where() seçici',/['"`][^'"`\n]*:(is|where)\(/],['.at()',/\]\.at\(|\w\.at\(-/],['mantıksal atama',/(\|\||&&|\?\?)=[^=]/],['structuredClone',/structuredClone\(/],['Object.hasOwn',/hasOwn\(/],['Promise.any',/Promise\.any\(/],['findLast',/\.findLast/],['randomUUID',/randomUUID/]])ok(!re.test(js),'kaynakta eski motorda olmayan işlev yok: '+ad,(js.match(re)||[''])[0]);
  ok(!/(^|[;{])inset:/m.test(css),'stilde "inset" kısaltması yok');ok(!/[^{}]*,[^{}]*:(focus-visible|has\()[^{}]*\{|[^{}]*:(focus-visible|has\()[^{}]*,[^{}]*\{/.test(css.replace(/@supports[^{]*\{/g,'')),'yeni seçiciler başka seçicilerle aynı kuralda değil');
  const srv=await startServer(),b=await browser();
  try{
    for(const [ad,W,H,tv] of [['TV',1280,720,true],['telefon',392,791,false]]){
      const c=await b.newContext({locale:'tr-TR',viewport:{width:W,height:H},hasTouch:!tv,isMobile:!tv,deviceScaleFactor:tv?1:2.75}),p=await c.newPage(),errs=[];p.on('pageerror',e=>errs.push(e.message));await p.addInitScript(tv=>{window.AndroidBridge={isTv:()=>tv}},tv);   // telefon: yaygın bir Android 15 modelinin gerçek ekranı
      await p.goto(srv.url);await until(p,()=>typeof play=='function'&&!document.querySelector('#intro'));
      if(tv){const g=await p.evaluate(()=>[+/Chrome\/(\d+)/.exec(navigator.userAgent)[1],!!document.querySelector('#gapfix')]);ok(g[1]==(g[0]<84),'boşluk düzeltmesi yalnızca gereken motorda devrede (Chrome '+g[0]+')',g.join())}
      // simge ile hemen yanındaki düz yazı arasındaki boşluk
      const ara=()=>p.evaluate(()=>{const o=[];for(const [s,k] of [['.wst span','b'],['.hb .btn','svg'],['.dbt .btn','svg'],['#thG button','.sw'],['#bn button','i']]){const e=[...document.querySelectorAll(s)].find(x=>x.offsetParent&&x.querySelector(k));if(!e)continue;const a=e.querySelector(k).getBoundingClientRect(),n=[...e.childNodes].filter(x=>x.nodeType==3&&x.data.trim()).pop();if(!n)continue;const g=document.createRange();g.selectNodeContents(n);const b=g.getBoundingClientRect();o.push([s,Math.round(Math.max(b.left-a.right,b.top-a.bottom)*10)/10])}return o}),bosluk=[...await ara()];
      await p.evaluate(async u=>{let m='#EXTM3U\n';for(let i=0;i<40;i++)m+=`#EXTINF:-1 group-title="Grup ${i%4}",Kanal ${i}\n${u}fx/hls/ok.m3u8?k=${i}\n#EXTINF:-1 group-title="Filmler ${i%4}",Film ${i} (2020)\n${u}fx/vod.mp4?f=${i}\n`;document.querySelectorAll('dialog[open]').forEach(d=>d.close());await ingest({text:m},'D');goPage('movie')},srv.url);
      await until(p,()=>document.querySelector('#v-movie .cd .ps')&&document.querySelectorAll('.hb button').length>1);await sleep(500);bosluk.push(...await ara());
      const r=await p.evaluate(()=>{const q=x=>document.querySelector(x).getBoundingClientRect(),a=q('#v-movie .cd .ps'),h=[...document.querySelectorAll('#v-movie .hb button')].filter(x=>x.offsetParent).map(x=>x.getBoundingClientRect());return{o:a.height/a.width,h:a.height,g:Math.max(h[1].left-h[0].right,h[1].top-h[0].bottom)}});
      ok(Math.abs(r.o-1.5)<.02&&r.h>80,ad+': film afişleri tam boyda',JSON.stringify(r));ok(r.g>=4,ad+': düğmeler birbirine yapışmıyor',r.g+'');
      await p.evaluate(()=>document.querySelector('#v-movie .cd').click());await sleep(700);const d=await p.evaluate(()=>{const e=document.querySelector('#det'),r=e.getBoundingClientRect(),i=e.querySelector('.dpo').getBoundingClientRect();return{a:e.open,t:r.top,b:innerHeight-r.bottom,h:r.height,i:i.height}});
      ok(d.a&&d.h>300&&d.t>=0&&d.b>=-1&&d.i>60&&(!tv||Math.abs(d.t-d.b)<4),ad+': detay sayfası dolu ve ekranın içinde',JSON.stringify(d));bosluk.push(...await ara());await p.evaluate(()=>{document.querySelector('#det').close();openDlg('look')});await sleep(200);bosluk.push(...await ara());await p.evaluate(()=>document.querySelectorAll('dialog[open]').forEach(d=>d.close()));
      ok(bosluk.length>=5&&!bosluk.some(x=>x[1]<(x[0]=='#bn button'?1:4)),ad+': simgeler yazıya yapışmıyor',JSON.stringify(bosluk));
      if(tv){await p.evaluate(()=>{openDlg('main');pushPg('other');pushPg('buf')});await sleep(200);ok(await p.evaluate(()=>document.activeElement.id=='perfM'),'ayar sayfası ilk seçeneğe odaklanıyor');
        await p.keyboard.press('Enter');await sleep(350);await p.keyboard.press('ArrowDown');await sleep(120);const s=await p.evaluate(()=>({a:SD.open,i:SD.contains(document.activeElement)}));await p.keyboard.press('Enter');await sleep(150);
        ok(s.a&&s.i&&await p.evaluate(()=>S.perf=='high'&&!SD.open),'TAMAM listeyi açıyor, aşağı tuşu listenin içinde kalıyor, seçim uygulanıyor',JSON.stringify(s))}
      if(!tv){const v=await p.evaluate(()=>{showReady(71);const x=document.querySelector('#uT').textContent;document.querySelector('#upd').close();return[vTx(70),vTx(71),vTx(100),x]});ok(v[0]=='0.7'&&v[1]=='0.71'&&v[2]=='1'&&/v0\.71\)/.test(v[3]),'sürüm 70 yerine 0.7 biçiminde yazılıyor',v.join(' | '))}
      ok(!errs.length,ad+': sayfa hatası yok',errs.join('|'));await c.close()}
  }catch(e){ok(false,'beklenmeyen hata',e.message)}
  await b.close();srv.close();finish('eski');
})();
