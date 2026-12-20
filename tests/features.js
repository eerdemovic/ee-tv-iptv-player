// Faz 1 özellik testleri. Çalıştırma: node tests/features.js
const {ok,finish,startServer,browser,openApp,until}=require('./lib');
const M3U=U=>`#EXTM3U
#EXTINF:-1 tvg-id="a" tvg-chno="101" group-title="Ulusal",Yüz Bir TV
${U}fx/hls/ok.m3u8
#EXTINF:-1 tvg-id="b" tvg-chno="7" group-title="Ulusal",Yedi TV
${U}raw/u/p/7.ts
#EXTINF:-1 tvg-id="c" group-title="Ulusal",Numarasız TV
${U}raw/u/p/8.ts
#EXTINF:-1 group-title="Filmler",Bir Film (2020)
${U}movie/u/p/1.mp4
`;
(async()=>{
  let U='';const srv=await startServer((u,q,r)=>{if(u=='/list.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(M3U(U));return true}return false});
  U=srv.url;const b=await browser();
  try{
    const {p,errs}=await openApp(b,srv.url);
    await p.evaluate(u=>ingest({url:u},'Numaralı liste',{url:u}),srv.url+'list.m3u');
    if(!await until(p,()=>S.lists.length==1&&IX&&IX.live.all.length==3,null,20000))throw new Error('liste eklenemedi');

    // --- Kanal numarası (tvg-chno / Xtream num)
    const nos=await p.evaluate(()=>IX.live.all.map(x=>[x.n,x.no||0]));
    ok(JSON.stringify(nos.map(x=>x[1]).sort((a,b)=>a-b))=='[0,7,101]','M3U tvg-chno okunuyor',JSON.stringify(nos));
    const xt=await p.evaluate(()=>{const r=xtParse({s:'http://h',u:'u',p:'p'},['[{"category_id":"1","category_name":"A"}]','[{"num":"42","name":"XT","stream_id":5,"category_id":"1"},{"name":"NoNum","stream_id":6,"category_id":"1"}]','[]','[]','[]','[]']);const a=Array.isArray(r)?r:(r.items||r.out||[]);return a.filter(x=>x.k=='live').map(x=>x.no||0)});
    ok(JSON.stringify(xt)=='[42,0]','Xtream num okunuyor',JSON.stringify(xt));
    ok(await p.evaluate(()=>chByNo(101)&&chByNo(101).n=='Yüz Bir TV'&&chByNo(7).n=='Yedi TV'&&chByNo(3)==null),'numaradan kanal bulma (101, 7; olmayan 3 → yok)');
    // Gerçek tuş basışıyla: oynatıcıda 1-0-1 yaz → 101 açılır
    await p.evaluate(()=>{const x=IX.live.all.find(y=>y.no==7);rows=IX.live.all.slice();play(x)});await p.waitForTimeout(1500);
    await p.keyboard.press('1');await p.keyboard.press('0');await p.keyboard.press('1');
    const toastTxt=await p.evaluate(()=>$('#toast').textContent);
    await p.waitForTimeout(1800);
    ok(await p.evaluate(()=>cur&&cur.no==101),'kumanda/klavye ile 101 yazınca doğru kanal açılıyor',JSON.stringify({toast:toastTxt,cur:await p.evaluate(()=>cur&&[cur.n,cur.no])}));
    ok(/101 · Yüz Bir TV/.test(toastTxt),'numara yazarken kanal adı gösteriliyor',toastTxt);
    // Numarasız listede eski davranış: sıra numarası
    ok(await p.evaluate(()=>{const keep=IX.live.all.map(x=>x.no);IX.live.all.forEach(x=>delete x.no);const r=rows.slice();rows=IX.live.all.slice();const res=chByNo(2)===rows[1];IX.live.all.forEach((x,i)=>{if(keep[i])x.no=keep[i]});rows=r;return res}),'numarasız listede sıra numarasıyla seçim (eski davranış)');

    // --- Tek kanal gizleme / geri gösterme
    await p.evaluate(()=>{const x=IX.live.all.find(y=>y.no==7);toggleFav(x);play(x)});await p.waitForTimeout(1200);
    await p.evaluate(()=>ctlMore(true));await p.waitForTimeout(300);
    ok(await p.evaluate(()=>getComputedStyle($('#bHide')).display!='none'),'canlı yayında "Kanalı gizle" düğmesi görünür');
    await p.evaluate(()=>$('#bHide').click());await p.waitForTimeout(400);
    const h=await p.evaluate(()=>({n:IX.live.all.length,has:IX.live.all.some(x=>x.no==7),saved:(S.hidCh||[]).length,rows:rows.some(x=>x&&x.no==7)}));
    ok(h.n==2&&!h.has&&h.saved==1&&!h.rows,'kanal listelerden ve kanal geçişinden kalktı',JSON.stringify(h));
    ok(await p.evaluate(()=>!recent('live').some(x=>x.no==7)&&!favs('live').some(x=>x.no==7)),'gizli kanal son izlenenler/favorilerde çıkmıyor');
    await p.evaluate(()=>{$('#q').value='yedi';doSearch()});await p.waitForTimeout(500);
    ok(!/Yedi TV/.test(await p.evaluate(()=>$('#qR').innerText)),'gizli kanal aramada çıkmıyor');
    await p.evaluate(()=>{ctlMore(false);setFull(false);saveNow()});await p.reload();
    if(!await until(p,()=>typeof IX!='undefined'&&IX&&IX.live.all.length==2,null,15000))ok(false,'yeniden açılışta gizleme kalıcı');else ok(true,'yeniden açılışta gizleme kalıcı');
    await p.evaluate(()=>openDlg('hide'));await p.waitForTimeout(300);
    ok(/Yedi TV/.test(await p.evaluate(()=>$('#hcL').innerText)),'Ayarlar → gizlenen kanallar listesinde görünüyor');
    await p.click('#hcL [data-uh]');await p.waitForTimeout(400);
    ok(await p.evaluate(()=>IX.live.all.length==3&&!(S.hidCh||[]).length&&/Gizlenmiş kanal yok/.test($('#hcL').innerText)),'"Göster" ile kanal geri geldi');
    await p.evaluate(()=>{$('#dlg').close();const m=IX.movie.all[0];play(m)});await p.waitForTimeout(800);await p.evaluate(()=>ctlMore(true));await p.waitForTimeout(300);
    ok(await p.evaluate(()=>getComputedStyle($('#bHide')).display=='none'),'filmde "Kanalı gizle" düğmesi görünmez');
    await p.evaluate(()=>{ctlMore(false);setFull(false)});
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'features testi: '+e.message)}
  await b.close();srv.close();finish('features')
})();
