// Oynatıcı motoru regresyon testleri: hls.js → mpegts.js → yerel oynatıcı geçişi ve hata mesajları.
// Çalıştırma: node tests/engine.js  (ffmpeg + playwright + hls.js/mpegts.js paketleri gerekir)
const {ok,finish,startServer,browser,openApp,vendor}=require('./lib');
(async()=>{
  if(!vendor('hls.min.js')||!vendor('mpegts.js')){ok(false,'hls.js / mpegts.js bulunamadı (npm install --no-save hls.js@1.5.17 mpegts.js@1.8.0)');return finish('engine')}
  const srv=await startServer(),b=await browser();
  try{
    const {p,errs}=await openApp(b,srv.url);
    // Bir yayını açar, oynamaya başlayana ya da süre dolana kadar bekler, durumu döndürür
    const run=async(u,k='live',ms=20000)=>{
      await p.evaluate(([u,k])=>{document.querySelector('#toast').style.display='none';play({k,n:'Test',g:'',key:'t'+Math.random(),u})},[u,k]);
      const t0=Date.now();let st;
      while(Date.now()-t0<ms){await p.waitForTimeout(400);
        st=await p.evaluate(()=>{const s=slots[0],c=s.cands&&s.cands[s.ci],tt=document.querySelector('#toast');return {rs:s.v.readyState,t:s.v.currentTime,e:c&&c.e,toast:tt.style.display=='block'?tt.textContent:''}});
        if(st.t>1.2||st.toast)break}
      st.ms=Date.now()-t0;return st};
    const U=srv.url;
    let s=await run(U+'fx/hls/ok.m3u8');ok(s.t>1.2&&s.e=='hls','HLS akışı hls.js ile oynuyor',JSON.stringify(s));
    s=await run(U+'bad/u/p/1.m3u8');ok(s.t>1.2&&s.e=='ts','m3u8 adresi HTML dönünce mpegts.js\'e geçiyor',JSON.stringify(s));
    s=await run(U+'raw/u/p/7');ok(s.t>1.2&&s.e=='ts','uzantısız ham TS oynuyor',JSON.stringify(s));
    s=await run(U+'raw/u/p/8.ts');ok(s.t>1.2&&s.e=='ts','.ts uzantılı ham TS oynuyor',JSON.stringify(s));
    s=await run(U+'lim/u/p/9.m3u8');ok(s.t==0&&/bağlantı|limit|hesap/i.test(s.toast),'403 → hesap/bağlantı limiti mesajı',JSON.stringify(s));
    s=await run(U+'nf/u/p/10.m3u8');ok(s.t==0&&!!s.toast,'404 → anlaşılır hata mesajı',JSON.stringify(s));
    s=await run(U+'fx/vod.mp4','movie');ok(s.t>1.2,'MP4 film (VOD) oynuyor',JSON.stringify(s));
    const eng=await p.evaluate(()=>S.eng);ok(eng&&Object.values(eng).length>0,'çalışan motor sunucu bazında hatırlanıyor',JSON.stringify(eng));
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'engine testi: '+e.message)}
  await b.close();srv.close();finish('engine')
})();
