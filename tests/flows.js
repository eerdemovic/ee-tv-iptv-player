// Temel kullanıcı akışları: M3U ekleme, EPG eşleşmesi, arama, favori, kaldığın yerden devam,
// sahte Xtream sunucusu (doğru / yanlış şifre) ve kimlik bilgisinin günlük/rapora sızmaması.
// Çalıştırma: node tests/flows.js
const {ok,finish,startServer,browser,openApp}=require('./lib');
const PW='S3cretPW-' + Math.random().toString(36).slice(2,8); // sızıntı aramak için benzersiz şifre
const now=new Date(),fmt=d=>d.toISOString().replace(/[-:T]/g,'').slice(0,14)+' +0000';
const M3U=U=>`#EXTM3U
#EXTINF:-1 tvg-id="haber.tr" tvg-logo="" group-title="Haber",Test Haber HD
${U}fx/hls/ok.m3u8
#EXTINF:-1 tvg-id="spor.tr" group-title="Spor",Test Spor
${U}raw/u/p/2
#EXTINF:-1 tvg-id="belgesel.tr" group-title="Belgesel",Test Belgesel
${U}raw/u/p/3.ts
#EXTINF:-1 group-title="Filmler",Deneme Filmi (2021)
${U}movie/u/p/11.mp4
#EXTINF:-1 group-title="Filmler",İkinci Film (2019)
${U}movie/u/p/12.mp4
#EXTINF:-1 group-title="Dizi",Deneme Dizisi S01 E01
${U}series/u/p/21.mp4
#EXTINF:-1 group-title="Dizi",Deneme Dizisi S01 E02
${U}series/u/p/22.mp4
`;
const EPG=`<?xml version="1.0" encoding="UTF-8"?><tv><channel id="haber.tr"><display-name>Test Haber HD</display-name></channel>
<programme start="${fmt(new Date(now-36e5))}" stop="${fmt(new Date(+now+36e5))}" channel="haber.tr"><title>Akşam Bülteni</title></programme>
<programme start="${fmt(new Date(+now+36e5))}" stop="${fmt(new Date(+now+72e5))}" channel="haber.tr"><title>Gece Haberleri</title></programme></tv>`;
// Sahte Xtream Codes player_api.php
function xtream(u,q,r){
  if(!u.startsWith('/xt/'))return false;
  const p=new URL(q.url,'http://x').searchParams,J=o=>{r.writeHead(200,{'content-type':'application/json'});r.end(JSON.stringify(o))};
  if(u.startsWith('/xt/live/')||u.startsWith('/xt/movie/')){r.writeHead(404);r.end();return true}
  if(p.get('username')!='demo'||p.get('password')!=PW){r.writeHead(401);r.end('unauthorized');return true}
  const a=p.get('action');
  if(!a)return J({user_info:{auth:1,status:'Active',username:'demo',exp_date:String(Math.floor(Date.now()/1000)+864e4),max_connections:'1',active_cons:'0',allowed_output_formats:['m3u8','ts']},server_info:{url:'127.0.0.1'}}),true;
  const D={get_live_categories:[{category_id:'1',category_name:'Ulusal'}],get_live_streams:[{num:1,name:'XT Kanal 1',stream_id:101,category_id:'1',epg_channel_id:'k1'},{num:2,name:'XT Kanal 2',stream_id:102,category_id:'1'}],
    get_vod_categories:[{category_id:'5',category_name:'Aksiyon'}],get_vod_streams:[{num:1,name:'XT Film',stream_id:501,category_id:'5',container_extension:'mp4',rating:'7.1'}],
    get_series_categories:[{category_id:'9',category_name:'Dram'}],get_series:[{num:1,name:'XT Dizi',series_id:901,category_id:'9',releaseDate:'2020-01-01'}]};
  return J(D[a]||[]),true;
}
(async()=>{
  const srv=await startServer((u,q,r)=>{
    if(u=='/list.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(M3U(srvUrl));return true}
    if(u=='/epg.xml'){r.writeHead(200,{'content-type':'application/xml'});r.end(EPG);return true}
    return xtream(u,q,r)});
  const srvUrl=srv.url,b=await browser();
  try{
    const {p,errs}=await openApp(b,srv.url);
    const consoleLog=[];p.on('console',m=>consoleLog.push(m.type()+': '+m.text().slice(0,200)));p.on('worker',w=>consoleLog.push('worker başladı '+w.url().slice(0,40)));
    const wait=async(fn,arg,ms=15000)=>{try{await p.waitForFunction(fn,arg,{timeout:ms});return true}catch(e){return false}};
    // 1) M3U bağlantısı ekleme (arayüzden)
    let T0=Date.now();const lap=m=>{console.log(`  süre: ${m} ${Date.now()-T0} ms`);T0=Date.now()};
    await p.evaluate(()=>openDlg('m3u'));await p.fill('#uN','Test listesi');await p.fill('#uU',srv.url+'list.m3u');lap('form');await p.click('#gU');lap('tıklama');
    await p.evaluate(()=>{window._tl=[];const t=$('#toast');new MutationObserver(()=>_tl.push(Math.round(performance.now())+' '+t.textContent.slice(0,30))).observe(t,{childList:true,characterData:true,subtree:true})});
    const added=await wait(()=>S.lists.length==1&&IX&&IX.live.all.length>0,null,60000);lap('liste yüklendi');console.log('  toast: '+(await p.evaluate(()=>_tl.join(' | '))));
    ok(added,'M3U listesi eklendi',await p.evaluate(()=>JSON.stringify({lists:S.lists.length,ix:!!IX,toast:$('#toast').textContent,dlg:$('#dlg').open,uU:$('#uU').value,ready:typeof itemsReady!='undefined'&&itemsReady})+' '+document.title));
    if(!added){
      const diag=await p.evaluate(async u=>{const to=(pr,ms)=>Promise.race([pr,new Promise(r=>setTimeout(()=>r('ZAMAN AŞIMI'),ms))]);const o={ua:navigator.userAgent};
        o.fetch=await to(fetch(u).then(r=>'fetch '+r.status).catch(e=>'fetch hata '+e.message),5000);
        o.nf=await to(nf(u).then(r=>'nf '+r.status).catch(e=>'nf hata '+e.message),8000);
        o.blobWorker=await to(new Promise(res=>{try{const w=new Worker(URL.createObjectURL(new Blob(['onmessage=e=>postMessage(e.data+1)'])));w.onmessage=e=>res('worker ok '+e.data);w.onerror=e=>res('worker hata '+e.message);w.postMessage(1)}catch(e){res('worker kurulamadı '+e.message)}}),5000);
        o.work=await to(work({text:'#EXTM3U\n#EXTINF:-1,T\nhttp://127.0.0.1/x.ts\n',lid:'diag'}).then(r=>'work n='+r.n).catch(e=>'work hata '+(e&&e.message)),8000);
        o.idb=await to(new Promise(res=>{const q=indexedDB.open('eetv');q.onsuccess=()=>res('idb ok v'+q.result.version);q.onerror=()=>res('idb hata');q.onblocked=()=>res('idb blocked')}),5000);
        return o},srv.url+'list.m3u');
      console.log('TANI: '+JSON.stringify(diag)+'\nKONSOL: '+consoleLog.slice(-15).join(' || '));
      throw new Error('liste eklenemedi, akış testi durduruldu')}
    const cnt=await p.evaluate(()=>({l:IX.live.all.length,m:IX.movie.all.length,s:IX.series.all.length}));
    ok(cnt.l==3&&cnt.m==2&&cnt.s>=1,'kanal/film/dizi ayrımı doğru',JSON.stringify(cnt));
    ok(await p.evaluate(()=>!document.querySelector('#v-home .wel')),'liste eklenince hoş geldin ekranı kalkar');
    // 2) EPG eşleşmesi
    await p.evaluate(u=>{S.epg=u;return loadEpg()},srv.url+'epg.xml');
    const ep=await p.evaluate(()=>{const c=IX.live.all.find(x=>x.id=='haber.tr'),r=c&&nn(c);return r&&[r.now&&r.now.t,r.next&&r.next.t]});
    ok(ep&&ep[0]=='Akşam Bülteni'&&ep[1]=='Gece Haberleri','EPG: şu an / sonraki program eşleşti',JSON.stringify(ep));
    // 3) Arama
    await p.evaluate(()=>{$('#q').value='spor';doSearch()});await p.waitForTimeout(600);
    ok(/Test Spor/.test(await p.evaluate(()=>$('#qR').innerText)),'arama sonucu bulundu');
    // 4) Favori ekle / çıkar
    const fav=await p.evaluate(()=>{const x=IX.movie.all[0];toggleFav(x);const a=S.fav.includes(x.key);toggleFav(x);return [a,S.fav.includes(x.key)]});
    ok(fav[0]&&!fav[1],'favori ekleme ve çıkarma');
    // 5) Kaldığın yerden devam
    const cw=await p.evaluate(()=>{const x=IX.movie.all[0];S.pos[x.key]=300;S.dur[x.key]=3600;S.rec=[x.key,...S.rec.filter(k=>k!=x.key)];return contList().some(y=>y.key==x.key)});
    ok(cw,'kaldığın yerden devam listesi');
    // 6) Kayıt kalıcılığı: sayfa yenilenince liste ve favoriler duruyor
    await p.evaluate(()=>{toggleFav(IX.live.all[0]);saveNow()});await p.reload();
    ok(await wait(()=>typeof IX!='undefined'&&IX&&S.lists.length==1&&S.fav.length==1),'yeniden açılışta liste ve favori korunuyor');
    // 7) Xtream: yanlış şifre → anlaşılır hata, liste eklenmez
    await p.evaluate(()=>openDlg('xt'));await p.fill('#xS',srv.url+'xt');await p.fill('#xU','demo');await p.fill('#xP','yanlis');await p.click('#gX');
    ok(await wait(()=>/reddetti|şifre|bağlanılamadı/i.test($('#toast').textContent)&&$('#toast').style.display=='block'),'Xtream yanlış şifre → hata mesajı',await p.evaluate(()=>$('#toast').textContent));
    ok(await p.evaluate(()=>S.lists.length==1),'yanlış şifrede liste eklenmedi');
    // 8) Xtream: doğru şifre
    await p.fill('#xP',PW);await p.click('#gX');
    ok(await wait(()=>S.lists.length==2),'Xtream listesi eklendi');
    const xc=await p.evaluate(()=>({l:IX.live.all.filter(x=>/^XT /.test(x.n)).length,m:IX.movie.all.filter(x=>/^XT /.test(x.n)).length,s:IX.series.all.filter(x=>/^XT /.test(x.n)).length}));
    ok(xc.l==2&&xc.m==1&&xc.s==1,'Xtream kanal/film/dizi sayıları',JSON.stringify(xc));
    // 9) Gizlilik: şifre hata günlüğüne ve sorun raporuna girmiyor
    await p.evaluate(()=>{const x=IX.live.all.find(y=>/^XT /.test(y.n));play(x)});await p.waitForTimeout(6000);
    const leak=await p.evaluate(pw=>{const r=typeof repText=='function'?(()=>{const c=$('#rpI');if(c)c.checked=true;return JSON.stringify(repText())})():'';return {errs:JSON.stringify(ERRS).includes(pw),rep:r.includes(pw),errsN:ERRS.length}},PW);
    ok(!leak.errs&&!leak.rep,'şifre hata günlüğünde ve sorun raporunda yok',JSON.stringify(leak));
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'flows testi: '+e.message)}
  await b.close();srv.close();finish('flows')
})();
