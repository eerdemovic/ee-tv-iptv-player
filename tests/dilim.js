// Dönüşüm dilimleri (tür tanıma, PIN penceresi, açılış, TV odağı, tema). Çalıştırma: node tests/dilim.js
const {ok,finish,startServer,browser,openApp,until}=require('./lib');
(async()=>{
  const srv=await startServer(),b=await browser();
  try{
    const {c,p,errs}=await openApp(b,srv.url);
    // --- Tür tanıma: [adres, grup, ad, beklenen]
    const K=[['http://h/live/u/p/1.m3u8','Sinema','X','live'],['http://h/live/u/p/1.ts','Filmler','X','live'],['http://h/a.m3u8','Sinema','Sinema Bir','live'],['http://h:80/u/p/123','SİNEMA','X','live'],['http://h/u/p/123.ts','Dizi','X','live'],
      ['http://h/a.m3u8','Film Kanalları','X','live'],['http://h/a.m3u8','DİZİ TV','X','live'],['http://h/a.ts','Haber','X','live'],['http://h/a','Ulusal','X','live'],['http://h/a.m3u8','Dizi','Dizi Kuşağı','live'],
      ['http://h/movie/u/p/1.mp4','Aksiyon','X','movie'],['http://h/movie/u/p/1.ts','Diziler','X','movie'],['http://h/x.mp4','Aksiyon','X','movie'],['http://h/x.mkv?t=1','Sinema','X','movie'],['http://h/x.m3u8','Filmler','Bir Film (2020)','movie'],['http://h/x.m3u8','VOD','X','movie'],['http://h/x.MP4','','X','movie'],
      ['http://h/series/u/p/1.mkv','Filmler','X','series'],['http://h/x.mp4','DİZİLER','X','series'],['http://h/x.mp4','Yerli','Ada S01E02','series'],['http://h/x.m3u8','Diziler','X','series'],['http://h/x.m3u8','Dizi','Ada S01E02','series'],['http://h/x.m3u8','TV Series','X','series']];
    const bad=await p.evaluate(K=>K.map(k=>[...k,kindOf(k[0],k[1],k[2])]).filter(k=>k[3]!=k[4]),K);
    ok(!bad.length,K.length+' adres/grup örneğinde tür doğru',JSON.stringify(bad));
    ok(await p.evaluate(()=>[...document.querySelectorAll('#ctl button')].every(b=>b.querySelectorAll('svg').length<2)),'oynatıcı düğmelerinde tek simge var');
    const B=[['Bölüm 1',1,'Bölüm 1'],['1. Bölüm',1,'Bölüm 1'],['Episode 01',1,'Bölüm 1'],['Episode 3',3,'Bölüm 3'],['E04',4,'Bölüm 4'],['1',1,'Bölüm 1'],['',2,'Bölüm 2'],['Kayıp Ada',5,'5. Kayıp Ada'],['5. Kayıp Ada',5,'5. Kayıp Ada'],['05 - Kayıp Ada',5,'5. Kayıp Ada'],['Bölüm 5: Kayıp Ada',5,'5. Kayıp Ada'],['24 Saat',2,'2. 24 Saat'],['1 Numara',1,'1. 1 Numara'],['Episode 7',2,'2. Episode 7']];
    const eb=await p.evaluate(B=>B.map(b=>[...b,typeof epT=='function'?epT({tt:b[0],meta:{ep:b[1]}}):'yok']).filter(b=>b[2]!=b[3]),B);ok(!eb.length,'bölüm adlarında numara bir kez yazılıyor',JSON.stringify(eb));
    // --- PIN penceresi
    ok(await p.evaluate(()=>!/[^\w.]prompt\(/.test([...document.scripts].map(s=>s.textContent).join('').replace(/\/\/.*$/gm,''))),'prompt() kullanılmıyor');
    await p.evaluate(u=>{S.pin='2580';window._L={k:'live',g:'XXX',n:'Kilitli',u:u+'fx/hls/ok.m3u8',key:'lock1'};play(_L)},srv.url);
    ok(await p.evaluate(()=>$('#pinD').open&&!full),'kilitli grupta PIN penceresi açılıyor, yayın başlamıyor');
    await p.waitForTimeout(80);await p.keyboard.type('1111');await p.keyboard.press('Enter');
    ok(await p.evaluate(()=>$('#pinD').open&&!full&&$('#pinE').textContent.length>3&&!$('#pinI').value),'yanlış PIN reddediliyor');
    await p.click('#pinD [data-p="x"]');ok(await p.evaluate(()=>!$('#pinD').open&&!full&&!unl.has('XXX')),'vazgeçince kilit duruyor');
    ok(await p.evaluate(async()=>{const D=$('#pinD');askPin(()=>{});D.close();askPin(()=>{});await new Promise(r=>setTimeout(r,200));const v=!!D._ok;D.close();await new Promise(r=>setTimeout(r,50));return v}),'PIN penceresi kapatılıp hemen açılınca çalışmaya devam ediyor');
    await p.evaluate(()=>play(_L));for(const d of '2580')await p.click(`#pinD [data-p="${d}"]`);await p.click('#pinD [data-p="ok"]');
    ok(await p.evaluate(()=>!$('#pinD').open&&full&&cur.key=='lock1'),'doğru PIN (tuş takımı) yayını açıyor');
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));await c.close();
    // TV: kumandayla
    const t=await openApp(b,srv.url,{init:()=>{window.AndroidBridge={isTv:()=>true}}});
    await t.p.evaluate(u=>{S.pin='14';play({k:'live',g:'XXX',n:'K',u:u+'fx/hls/ok.m3u8',key:'l2'})},srv.url);await t.p.waitForTimeout(120);
    for(const k of ['Enter','ArrowDown','Enter','ArrowDown','ArrowDown','ArrowRight','ArrowRight','Enter']){await t.p.keyboard.press(k);await t.p.waitForTimeout(130)}
    ok(await t.p.evaluate(()=>!$('#pinD').open&&full),'TV: PIN yalnızca kumanda tuşlarıyla girilebiliyor',await t.p.evaluate(()=>$('#pinI').value+' '+document.activeElement.dataset.p));
    ok(!t.errs.length,'TV: sayfa hatası yok',t.errs.join(' | '));await t.c.close();
    // --- Tema geçişi: yalnızca hiç değiştirilmemiş eski varsayılan yeni temaya geçer
    for(const [ad,eski,bek] of [['1.02 varsayılanı',{thV:2,theme:'brand',acc2:'#6f9cf5'},['brand','#ef7155']],['1.02 kendi rengi',{thV:2,theme:'brand',acc2:'#33aa55'},['brand','#33aa55']],['eski varsayılan',{theme:'night',acc2:'#2fe0c0'},['brand','#ef7155']],['0.91 varsayılanı',{thV:1,theme:'brand',acc2:'#4c8dff'},['brand','#ef7155']],['0.91 kendi vurgusu',{thV:1,theme:'brand',acc2:'#ff0055'},['brand','#ff0055']],['yeni kurulum',{},['brand','#ef7155']],['elle seçilmiş tema',{theme:'ruby',acc2:'#ff4d6d'},['ruby','#ff4d6d']],['elle seçilmiş vurgu',{theme:'night',acc2:'#ffcc00'},['night','#ffcc00']],['geçişten sonra Gece seçen',{thV:1,theme:'night',acc2:'#2fe0c0'},['night','#2fe0c0']]]){
      const x=await openApp(b,srv.url,{init:`if(!localStorage.eetv)localStorage.eetv=${JSON.stringify(JSON.stringify(eski))}`});const r=await x.p.evaluate(()=>[S.theme,S.acc2]);ok(JSON.stringify(r)==JSON.stringify(bek),'tema geçişi: '+ad,JSON.stringify(r));await x.c.close()}
    // --- Açılış: ilk kurulumda tam, sonra içerik hazır olunca kapanır
    const a=await openApp(b,srv.url,{viewport:{width:390,height:844}});const ac=async()=>{await a.p.reload();const ok1=await until(a.p,()=>typeof PERF!='undefined'&&!document.querySelector('#intro:not(.out)'),null,8000);return ok1&&a.p.evaluate(()=>performance.now())};
    await a.p.evaluate(u=>{let m='#EXTM3U\n';for(let i=0;i<8;i++)m+=`#EXTINF:-1 tvg-id="k${i}" group-title="Ulusal",Uzun Deneme Kanalı ${i}\n${u}fx/hls/ok.m3u8?c=${i}\n`;return ingest({text:m},'Y',{})},srv.url);
    const sure=await ac();ok(sure&&sure<1900,`ikinci açılışta giriş animasyonu kısa (${Math.round(sure)} ms, sınır 1900)`);
    // --- Ana ekran "Şu an yayında" (EPG sonradan gelir) + telefonda oynatıcı başlığı
    await a.p.waitForTimeout(500);const on=await a.p.evaluate(()=>{const n=Date.now();S.rec=[];S.fav=[];const E={};for(let i=0;i<8;i++)E['k'+i]=[{s:n-6e5,e:n+6e5,t:'Program '+i}];goPage('home');epg=E;paint();const h=$('#hOn');return{n:h?h.querySelectorAll('.kc .ep').length:-1,top:h?h.getBoundingClientRect().top:-1}});
    ok(on.n==8&&on.top<844,'ana ekranda "Şu an yayında" rafı EPG gelince ilk ekranda görünüyor',JSON.stringify(on));
    for(const w of [320,360,390,430]){await a.p.setViewportSize({width:w,height:800});await a.p.evaluate(()=>{body.classList.add('mob','touch');play(IX.live.all[0])});await a.p.waitForTimeout(500);
      const r=await a.p.evaluate(()=>{M.classList.remove('idle');const h=$('#iN');return{t:h.textContent,f:h.scrollWidth<=h.clientWidth,v:getComputedStyle($('#info')).display!='none',y:h.getBoundingClientRect().top}});ok(r.v&&r.f&&r.t.length>=18&&r.y<100,'oynatıcı başlığı tam okunuyor ('+w+' px)',JSON.stringify(r));await a.p.evaluate(()=>{stopAll();setFull(false)})}
    ok(await a.p.evaluate(()=>!/user-scalable|maximum-scale/.test(document.querySelector('meta[name=viewport]').content)),'web: yakınlaştırma serbest');
    ok(!a.errs.length,'telefon: sayfa hatası yok',a.errs.join(' | '));await a.c.close();
    // --- M3U dizi gruplama + simgeler
    const d=await openApp(b,srv.url);
    const M3=`#EXTM3U
#EXTINF:-1 group-title="Diziler",Ada Günleri S01E02
${srv.url}series/u/p/2.mp4
#EXTINF:-1 group-title="Diziler",Ada Günleri S01E01 Başlangıç
${srv.url}series/u/p/1.mp4
#EXTINF:-1 group-title="Diziler",ADA GÜNLERİ S02 E01
${srv.url}series/u/p/3.mp4
#EXTINF:-1 group-title="Diziler",Kule 1. Sezon 4. Bölüm
${srv.url}series/u/p/4.mp4
#EXTINF:-1 group-title="Diziler",Kule 1. Sezon 5. Bölüm
${srv.url}series/u/p/5.mp4
#EXTINF:-1 group-title="Diziler",Tek Kayıt
${srv.url}series/u/p/6.mp4
#EXTINF:-1 group-title="Haber",Haber
${srv.url}live/u/p/7.m3u8
`;
    await d.p.evaluate(async([m,u])=>{await ingest({text:m},'D',{});const k=S.lists[0].id+':'+u+'series/u/p/2.mp4';S.fav=[k];S.rec=[k];S.pos[k]=120;S.dur[k]=1500;saveNow()},[M3,srv.url]);await d.p.reload();await until(d.p,()=>typeof IX!='undefined'&&IX);
    const g=await d.p.evaluate(()=>({n:IX.series.all.map(x=>x.n+':'+(x.eps?x.eps.map(e=>e.meta.season+'.'+e.meta.ep).join(','):'-')),fav:favs('series').length,cont:contList().map(x=>x.meta.ep),cnt:S.cnt.series}));
    ok(JSON.stringify(g.n)==JSON.stringify(['Ada Günleri:1.1,1.2,2.1','Kule:1.4,1.5','Tek Kayıt:-'])&&g.cnt==3,'M3U bölümleri dizide toplanıyor, sıralı',JSON.stringify(g));
    ok(g.fav==1&&g.cont[0]==2,'gruplama öncesi favori bölüm ve kaldığı yer korunuyor',JSON.stringify(g));
    await d.p.waitForTimeout(1500);await d.p.evaluate(()=>openDetail(IX.series.all[0]));await d.p.waitForTimeout(300);
    ok(await d.p.evaluate(()=>$('#dSe').children.length==2&&$('#dEp').querySelectorAll('.ep2').length==2),'dizi penceresinde sezonlar ve bölümler');
    await d.p.evaluate(()=>$('#dSe').children[1].click());await d.p.evaluate(()=>$('#dEp .ep2').click());ok(await d.p.evaluate(()=>cur&&cur.meta&&cur.meta.season==2&&cur.meta.ep==1&&S.lastEp[cur.sk].s==2),'2. sezon 1. bölüm oynatılıyor ve "kaldığın yer" kaydediliyor');
    await d.p.evaluate(()=>{stopAll();setFull(false);goPage('home');openDlg('main')});await d.p.waitForTimeout(200);
    const em=await d.p.evaluate(()=>[...document.querySelectorAll('button,option')].filter(x=>[...x.textContent].some(c=>/[\u{1F300}-\u{1F5FF}\u{1F600}-\u{1FAFF}\u23e9-\u23fa\u2b07\u25b6\u2328]/u.test(c))).map(x=>x.id+':'+x.textContent.slice(0,20)));ok(!em.length,'düğme ve seçeneklerde emoji yok',JSON.stringify(em));
    const nl=await d.p.evaluate(()=>[...document.querySelectorAll('button')].filter(x=>!x.textContent.trim()&&!x.title&&!x.getAttribute('aria-label')&&!x.closest('[aria-hidden=true]')).map(x=>x.id+'|'+x.className));ok(!nl.length,'yalnız simgeli düğmelerin adı var',JSON.stringify(nl));
    ok(!d.errs.length,'dizi/simge: sayfa hatası yok',d.errs.join(' | '));await d.c.close();
    // --- TV: Canlı TV açılınca ilk odak kanalda, OK kanalı açar
    const v=await openApp(b,srv.url,{init:()=>{window.AndroidBridge={isTv:()=>true}}});await v.p.evaluate(u=>{let m='#EXTM3U\n';for(let i=0;i<8;i++)m+=`#EXTINF:-1 tvg-id="k${i}" group-title="Ulusal",K${i}\n${u}fx/hls/ok.m3u8?c=${i}\n`;return ingest({text:m},'Y',{})},srv.url);
    await until(v.p,()=>!document.querySelector('#intro'));ok(await v.p.evaluate(()=>$('#v-home').contains(document.activeElement)),'TV: açılıştan sonra odak ana ekranda');await v.p.evaluate(()=>{const n=Date.now();epg={k0:[{s:n-6e5,e:n+6e5,t:'P'}]};paint();[...document.querySelectorAll('#tn button')][1].focus()});await v.p.keyboard.press('Enter');await v.p.waitForTimeout(700);
    ok(await v.p.evaluate(()=>PG=='live'&&document.activeElement.classList.contains('kc')&&$('#lGd').offsetParent!=null),'TV: Canlı TV açılınca odak ilk kanalda',await v.p.evaluate(()=>document.activeElement.outerHTML.slice(0,80)));
    await v.p.keyboard.press('Enter');await v.p.waitForTimeout(400);ok(await v.p.evaluate(()=>full&&cur.n=='K0'),'TV: OK tuşu kanalı açıyor');await v.c.close();
  }catch(e){ok(false,'dilim testi',e.message)}
  await b.close();srv.close();finish('dilim');
})();
