// Sürüm yükseltme (migration) testi: eski bir sürümün index.html'i git geçmişinden alınır, aynı tarayıcı profilinde
// liste/favori/izleme konumu/tema kaydedilir, sonra güncel sürüm açılır ve verinin korunduğu doğrulanır.
// Çalıştırma: node tests/migration.js   (git geçmişi gerekir; CI'da checkout fetch-depth: 0)
const fs=require('fs'),path=require('path'),{execFileSync}=require('child_process');
const {ROOT,FIX,ok,finish,startServer,browser,until}=require('./lib');
const OLD=[['v27','2e616c5'],['v19','dcc4590']];
const M3U=U=>`#EXTM3U\n#EXTINF:-1 tvg-id="a" group-title="Haber",Eski Kanal\n${U}fx/hls/ok.m3u8\n#EXTINF:-1 group-title="Filmler",Eski Film\n${U}movie/u/p/1.mp4\n`;
(async()=>{
  const olds=[];
  for(const [tag,sha] of OLD){try{const f=path.join(FIX,`old-${tag}.html`);if(!fs.existsSync(f))fs.writeFileSync(f,execFileSync('git',['show',`${sha}:index.html`],{cwd:ROOT,maxBuffer:64<<20}));olds.push([tag,f])}
    catch(e){ok(false,`${tag} (${sha}) git geçmişinden alınamadı — CI'da fetch-depth: 0 gerekli`)}}
  let srvUrl='';
  const srv=await startServer((u,q,r)=>{
    if(u=='/list.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(M3U(srvUrl));return true}
    const m=/^\/old-(v\d+)\.html$/.exec(u);if(m){r.writeHead(200,{'content-type':'text/html; charset=utf-8'});r.end(fs.readFileSync(path.join(FIX,`old-${m[1]}.html`)));return true}
    return false});
  srvUrl=srv.url;const b=await browser();
  for(const [tag] of olds){
    // İngilizce cihaz: mevcut kullanıcı yine de Türkçe'de kalmalı
    const c=await b.newContext({locale:'en-US',viewport:{width:1280,height:720}});const p=await c.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
    try{
      // 1) Eski sürümde veri oluştur
      await p.goto(srv.url+`old-${tag}.html`);if(!await until(p,()=>typeof ingest=='function'&&typeof S=='object',null,15000))throw new Error('bekleme zaman aşımı');await p.waitForTimeout(1000);
      await p.evaluate(u=>ingest({url:u},'Eski liste',{url:u}),srv.url+'list.m3u');
      if(!await until(p,()=>S.lists.length==1&&typeof MAP!='undefined'&&MAP.size>0,null,15000))throw new Error('bekleme zaman aşımı');
      const before=await p.evaluate(()=>{const it=[...MAP.values()],mv=it.find(x=>x.k=='movie'),lv=it.find(x=>x.k=='live');
        if(typeof toggleFav=='function')toggleFav(lv);else{S.fav=[lv.key]}
        S.pos[mv.key]=321;S.dur=S.dur||{};S.dur[mv.key]=5400;S.rec=[mv.key,lv.key];S.theme='ocean';S.pin='4321';S.autoLast=true;
        (typeof saveNow=='function'?saveNow:save)();return {lists:S.lists.length,fav:S.fav.slice(),pos:S.pos[mv.key],mv:mv.key,items:MAP.size}});
      await p.waitForTimeout(800);
      // 2) Güncel sürümü aynı profilde aç
      await p.goto(srv.url);if(!await until(p,()=>typeof play=='function'&&typeof IX!='undefined'&&IX,null,20000))throw new Error('bekleme zaman aşımı');await p.waitForTimeout(800);
      const after=await p.evaluate(mv=>({lists:S.lists.length,fav:S.fav.slice(),pos:S.pos[mv],items:MAP.size,theme:S.theme,pin:S.pin,autoLast:S.autoLast,lang:S.lang,htmlLang:document.documentElement.lang,
        cont:contList().some(x=>x.key==mv),home:!document.querySelector('#v-home .wel')}),before.mv);
      const d=JSON.stringify({before,after});
      ok(after.lists==before.lists&&after.items==before.items,`${tag} → güncel: listeler ve içerik korunuyor`,d);
      ok(JSON.stringify(after.fav)==JSON.stringify(before.fav),`${tag} → güncel: favoriler korunuyor`,d);
      ok(after.pos==before.pos&&after.cont,`${tag} → güncel: izleme konumu ve "devam et" korunuyor`,d);
      ok(after.theme=='ocean'&&after.pin=='4321'&&after.autoLast===true,`${tag} → güncel: tema, PIN ve ayarlar korunuyor`,d);
      ok(after.lang=='tr'&&after.htmlLang=='tr',`${tag} → güncel: mevcut kullanıcı İngilizce cihazda da Türkçe kalıyor`,d);
      ok(after.home,`${tag} → güncel: ana sayfa (hoş geldin değil) açılıyor`,d);
      const cur=errs.filter(e=>!/old-/.test(e));ok(!cur.length,`${tag} → güncel: sayfa hatası yok`,cur.join(' | '));
    }catch(e){ok(false,`${tag} migration testi: `+e.message)}
    await c.close();
  }
  await b.close();srv.close();finish('migration')
})();
