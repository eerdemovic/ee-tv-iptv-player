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

    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'features testi: '+e.message)}
  await b.close();srv.close();finish('features')
})();
