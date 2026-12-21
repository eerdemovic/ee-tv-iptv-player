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
    // --- PIN penceresi
    ok(await p.evaluate(()=>!/[^\w.]prompt\(/.test([...document.scripts].map(s=>s.textContent).join('').replace(/\/\/.*$/gm,''))),'prompt() kullanılmıyor');
    await p.evaluate(u=>{S.pin='2580';window._L={k:'live',g:'XXX',n:'Kilitli',u:u+'fx/hls/ok.m3u8',key:'lock1'};play(_L)},srv.url);
    ok(await p.evaluate(()=>$('#pinD').open&&!full),'kilitli grupta PIN penceresi açılıyor, yayın başlamıyor');
    await p.waitForTimeout(80);await p.keyboard.type('1111');await p.keyboard.press('Enter');
    ok(await p.evaluate(()=>$('#pinD').open&&!full&&$('#pinE').textContent.length>3&&!$('#pinI').value),'yanlış PIN reddediliyor');
    await p.click('#pinD [data-p="x"]');ok(await p.evaluate(()=>!$('#pinD').open&&!full&&!unl.has('XXX')),'vazgeçince kilit duruyor');
    await p.evaluate(()=>play(_L));for(const d of '2580')await p.click(`#pinD [data-p="${d}"]`);await p.click('#pinD [data-p="ok"]');
    ok(await p.evaluate(()=>!$('#pinD').open&&full&&cur.key=='lock1'),'doğru PIN (tuş takımı) yayını açıyor');
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));await c.close();
    // TV: kumandayla
    const t=await openApp(b,srv.url,{init:()=>{window.AndroidBridge={isTv:()=>true}}});
    await t.p.evaluate(u=>{S.pin='14';play({k:'live',g:'XXX',n:'K',u:u+'fx/hls/ok.m3u8',key:'l2'})},srv.url);await t.p.waitForTimeout(120);
    for(const k of ['Enter','ArrowDown','Enter','ArrowDown','ArrowDown','ArrowRight','ArrowRight','Enter']){await t.p.keyboard.press(k);await t.p.waitForTimeout(130)}
    ok(await t.p.evaluate(()=>!$('#pinD').open&&full),'TV: PIN yalnızca kumanda tuşlarıyla girilebiliyor',await t.p.evaluate(()=>$('#pinI').value+' '+document.activeElement.dataset.p));
    ok(!t.errs.length,'TV: sayfa hatası yok',t.errs.join(' | '));await t.c.close();
  }catch(e){ok(false,'dilim testi',e.message)}
  await b.close();srv.close();finish('dilim');
})();
