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
  // Sahte Xtream: 1 dizi, 1. sezonda 3 bölüm (bölüm dosyaları test videosuna yönlenir)
  const XT=(u,q,r)=>{if(u.startsWith('/xt/series/')){r.writeHead(302,{location:'/fx/vod.mp4'});r.end();return true}
    if(u!='/xt/player_api.php')return false;const a=new URL(q.url,'http://x').searchParams.get('action'),J=o=>{r.writeHead(200,{'content-type':'application/json'});r.end(JSON.stringify(o));return true};
    if(!a)return J({user_info:{auth:1,status:'Active'},server_info:{}});
    if(a=='get_series_categories')return J([{category_id:'9',category_name:'Dram'}]);
    if(a=='get_series')return J([{name:'Test Dizisi',series_id:77,category_id:'9',cover:''}]);
    if(a=='get_series_info')return J({info:{name:'Test Dizisi'},episodes:{'1':[1,2,3].map(n=>({id:String(700+n),episode_num:n,title:'Bölüm '+n,container_extension:'mp4',info:{}}))}});
    return J([])};
  let U='';const srv=await startServer((u,q,r)=>{if(u=='/list.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(M3U(U));return true}return XT(u,q,r)});
  U=srv.url;const b=await browser();
  try{
    const {p,errs}=await openApp(b,srv.url);
    await p.evaluate(u=>ingest({url:u},'Numaralı liste',{url:u}),srv.url+'list.m3u');
    if(!await until(p,()=>S.lists.length==1&&IX&&IX.live.all.length==3,null,20000))throw new Error('liste eklenemedi');

    // --- Kanal kartında program çubuğu: ince çubuk ve doğru doluluk (bölüm düğmesinin .ep stiliyle karışmamalı)
    for(const m of ['','tv','mob']){
      const e=await p.evaluate(async m=>{const o=body.className,E0=epg,n=Date.now();if(m)body.classList.add(m);epg={a:[{s:n-15*6e4,e:n+45*6e4,t:'Program'}]};goPage('live');renderLive();await new Promise(r=>setTimeout(r,300));
        const x=document.querySelector('#v-live .kc .ep'),i=x&&x.firstElementChild,r=x&&{h:x.getBoundingClientRect().height,f:i.getBoundingClientRect().width/x.getBoundingClientRect().width,ih:i.getBoundingClientRect().height};body.className=o;epg=E0;goPage('home');return r},m);
      ok(e&&e.h>=2&&e.h<=5&&Math.abs(e.ih-e.h)<.1&&Math.abs(e.f-.25)<.02,'kanal kartı program çubuğu ince ve %25 dolu ('+(m||'masaüstü')+')',JSON.stringify(e));
    }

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
    // --- Bölüm izlendi işareti
    await p.evaluate(c=>ingest({xt:c},'XT',{xt:c}),{s:srv.url+'xt',u:'demo',p:'pw'});
    if(!await until(p,()=>S.lists.length==2&&IX.series.all.some(x=>x.n=='Test Dizisi'),null,20000))throw new Error('Xtream dizi listesi eklenemedi');
    await p.evaluate(()=>openDetail(IX.series.all.find(x=>x.n=='Test Dizisi')));
    ok(await until(p,()=>DEPS.length==3,null,10000),'dizi detayında 3 bölüm listelendi');
    ok(await p.evaluate(()=>!document.querySelector('#dEp .seen')),'başta hiçbir bölüm izlendi değil');
    // 2. bölümü sonuna kadar izle (ended) → izlendi
    await p.evaluate(()=>play(DEPS[1]));await until(p,()=>V().readyState>=2,null,10000);
    await p.evaluate(()=>{const v=V();v.currentTime=Math.max(0,v.duration-1.5)});
    ok(await until(p,()=>!!(S.seen&&S.seen[DEPS[1].key]),null,12000),'sonuna kadar izlenen bölüm "izlendi" olarak kaydedildi');
    await p.evaluate(()=>{nxHide&&nxHide();setFull(false)});
    await p.evaluate(()=>openDetail(IX.series.all.find(x=>x.n=='Test Dizisi')));await until(p,()=>DEPS.length==3,null,10000);
    const marks=await p.evaluate(()=>[...document.querySelectorAll('#dEp .ep2')].map(b=>!!b.querySelector('.seen')));
    ok(JSON.stringify(marks)=='[false,true,false]','bölüm listesinde yalnızca 2. bölümde ✓ var',JSON.stringify(marks));
    // %90 kuralı ve kayıt sınırı
    ok(await p.evaluate(()=>{S.seen={};for(let i=0;i<3005;i++)S.seen['k'+i]=i+1;markSeen({k:'movie',key:'yeni'});const n=Object.keys(S.seen).length;return n==3000&&S.seen.yeni&&!S.seen.k0}),'izlendi kaydı 3000 ile sınırlı (en eskiler silinir)');
    ok(await p.evaluate(()=>{const b=Object.keys(S.seen).length;markSeen({k:'live',key:'canli'});return Object.keys(S.seen).length==b}),'canlı yayın izlendi olarak işaretlenmez');
    await p.evaluate(()=>$('#dlg').open&&$('#dlg').close());
    // --- Ses dili tercihi
    ok(await p.evaluate(()=>audKey('tur','audio_2')=='tr'&&audKey('','Türkçe Dublaj')=='tr'&&audKey('eng','')=='en'&&audKey('','Orijinal')=='orig'&&audKey('','Ses 3')=='ses 3'),'ses parçası adlarından dil eşleştirme (tur / Türkçe Dublaj / eng / Orijinal)');
    const playML=async()=>{await p.evaluate(u=>play({k:'movie',n:'Çok sesli',g:'',key:'ml'+Math.random(),u}),srv.url+'fx/ml/master.m3u8');return until(p,()=>A().hls&&A().hls.audioTracks.length==2&&A().v.readyState>=2,null,15000)};
    ok(await playML(),'iki ses parçalı yayın açıldı');
    const first=await p.evaluate(()=>[A().hls.audioTrack,audInfo(A()).map(x=>x.k)]);ok(first[1][first[0]]=='en','başlangıçta varsayılan ses İngilizce (test anlamlı)',JSON.stringify(first));
    await p.evaluate(()=>{const i=audInfo(A()).findIndex(x=>x.k=='tr');setAud(A(),i,true)});
    ok(await p.evaluate(()=>S.audPref=='tr'),'kullanıcı Türkçe sesi seçince tercih kaydedildi',JSON.stringify(first));
    await p.evaluate(()=>setFull(false));
    ok(await playML()&&await until(p,()=>audInfo(A())[A().hls.audioTrack].k=='tr',null,6000),'sonraki yayında Türkçe ses otomatik seçildi',JSON.stringify(await p.evaluate(()=>[A().hls.audioTrack,audInfo(A()).map(x=>x.k)])));
    await p.evaluate(()=>{S.audPref='de';setFull(false)});
    ok(await playML()&&await p.evaluate(async()=>{await new Promise(r=>setTimeout(r,800));return A().hls.audioTrack>=0}),'tercih edilen dil yoksa yayın bozulmuyor (dokunulmaz)');
    await p.evaluate(()=>{S.audPref='';setFull(false)});
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'features testi: '+e.message)}
  await b.close();srv.close();finish('features')
})();
