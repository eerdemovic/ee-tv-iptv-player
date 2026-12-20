// Faz 3: hassas log maskeleme + açılış/ilk görüntü ölçümü. Çalıştırma: node tests/faz3.js
const {ok,finish,startServer,browser,openApp,until}=require('./lib');
(async()=>{
  const srv=await startServer(()=>false);const b=await browser();
  try{
    const {p,errs}=await openApp(b,srv.url);
    const SEC=['gizliKullanici','Parola123x','tok_ABC987'];
    const m=await p.evaluate(()=>[
      mask('http://srv.example:8080/get.php?username=gizliKullanici&password=Parola123x&type=m3u'),
      mask('hata: username=gizliKullanici&password=Parola123x'),
      mask('akış /live/gizliKullanici/Parola123x/123.ts açılamadı'),
      mask('rtmp://cdn.example/app?token=tok_ABC987'),
      mask('token: tok_ABC987'),
      mask('Normal hata mesajı 404')]);
    ok(m.slice(0,5).every(s=>!['gizliKullanici','Parola123x','tok_ABC987'].some(x=>s.includes(x))),'adres, parametre ve Xtream yolu maskeleniyor',JSON.stringify(m));
    ok(m[5]=='Normal hata mesajı 404','hassas olmayan metin değişmiyor',m[5]);
    await p.evaluate(()=>{logErr('oynatma: /movie/gizliKullanici/Parola123x/9.mp4 password=Parola123x');window.dispatchEvent(new ErrorEvent('error',{message:'x http://a.b/c?username=gizliKullanici'}))});
    const er=await p.evaluate(()=>JSON.stringify(ERRS));
    ok(!SEC.some(x=>er.includes(x))&&er.includes('***'),'hata kaydına (ERRS) gizli bilgi yazılmıyor',er);
    await p.evaluate(()=>{$('#rpT').value='Liste http://h.example/get.php?username=gizliKullanici&password=Parola123x açılmıyor';$('#rpI').checked=true});
    const rp=await p.evaluate(()=>JSON.stringify(repText()));
    ok(!SEC.some(x=>rp.includes(x))&&/"perf":\{/.test(rp),'hata bildirimi metni maskeleniyor, ölçümler ekleniyor',rp.slice(0,300));
    // ölçüm: açılış ve ilk görüntü
    await p.evaluate(u=>{const c={k:'live',key:'t1',n:'Ölçüm',u:u+'fx/hls/ok.m3u8',g:'x'};play(c)},srv.url);
    await until(p,()=>PERF.sw.length>0,null,20000);
    const pf=await p.evaluate(()=>perfSum());
    ok(pf.n>=1&&pf.last>0&&pf.last<20000,'yayın açılışı (ilk görüntü) ölçülüyor',JSON.stringify(pf));
    await p.evaluate(()=>{setFull(false);openDlg('buf')});await p.waitForTimeout(300);
    const tx=await p.evaluate(()=>$('#pfR').textContent);
    ok(/Yayın açılışı \(ilk görüntü\): \d+\.\d s/.test(tx),'Ayarlar → Performans ekranında ölçüm görünüyor',tx);
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'Faz 3 testi',e.message)}
  await b.close();srv.close();finish('faz3');
})();
