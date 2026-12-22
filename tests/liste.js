// Çoklu listeden aktif liste seçimi
const {ROOT,ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
const A='#EXTM3U\n#EXTINF:-1 group-title="A",Kanal A1\nhttp://a.test/live/u/p/1.ts\n#EXTINF:-1 group-title="A",A Filmi\nhttp://a.test/movie/u/p/2.mp4\n';
const B='#EXTM3U\n#EXTINF:-1 group-title="B",Kanal B1\nhttp://b.test/live/u/p/9.ts\n#EXTINF:-1 group-title="B",B Filmi\nhttp://b.test/movie/u/p/8.mp4\n';
(async()=>{const srv=await startServer((u,q,r)=>{if(u=='/a.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(A);return true}if(u=='/b.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(B);return true}});
const b=await browser();const {c,p,errs}=await openApp(b,srv.url,{viewport:{width:1280,height:720},init:'window.AndroidBridge={isTv:()=>true,nvPlay(){},nvOk:()=>false,pairStart:()=>"",pairStop(){},pairReply(){}}'});
await until(p,()=>typeof addUrl=='function'&&!document.querySelector('#intro'));
await p.evaluate(u=>addUrl('A listesi',u),srv.url+'a.m3u');await until(p,()=>S.lists.length==1&&itemsReady);
await p.evaluate(u=>addUrl('B listesi',u),srv.url+'b.m3u');await until(p,()=>S.lists.length==2&&ITEMS.length>=4);
const live=()=>p.evaluate(()=>{IX=buildIndex();return IX.live.all.map(x=>x.n).sort()});
ok((await p.evaluate(()=>!S.actL)),'başlangıçta etkin liste yok (tümü)');
ok(JSON.stringify(await live())=='["Kanal A1","Kanal B1"]','tümü seçiliyken iki listenin kanalları da görünüyor',JSON.stringify(await live()));
// Listelerim panelini aç ve B'yi etkinleştir
await p.evaluate(()=>{openDlg('menu');pushPg('lists')});await until(p,()=>document.querySelectorAll('#ls [data-act]').length==3);
const bId=await p.evaluate(()=>S.lists[1].id);
await p.evaluate(id=>document.querySelector(`#ls [data-act="${id}"]`).click(),bId);
await sleep(200);
ok(await p.evaluate(id=>S.actL==id,bId),'B etkinleştirildi (S.actL)');
ok(JSON.stringify(await live())=='["Kanal B1"]','yalnızca B listesinin kanalı görünüyor',JSON.stringify(await live()));
ok(await p.evaluate(()=>!!document.querySelector('#ls .lsel.act')&&/Aktif/.test(document.querySelector('#ls .lsel.act').textContent)),'etkin liste arayüzde ✓ Aktif ile işaretli');
// Arama da süzülüyor mu
const sr=await p.evaluate(()=>{const r={live:[],movie:[],series:[]};for(const x of ITEMS){if(x.hid)continue;const s=FOLD(dn(x));if(s.includes('kanal'))r[x.k].push(dn(x))}return r.live.sort()});
ok(JSON.stringify(sr)=='["Kanal B1"]','arama da yalnızca etkin listeyi veriyor',JSON.stringify(sr));
// Tümü'ne dön
await p.evaluate(()=>document.querySelector('#ls [data-act=""]').click());await sleep(150);
ok(JSON.stringify(await live())=='["Kanal A1","Kanal B1"]','Tümü seçilince tekrar hepsi görünüyor');
// Etkin liste silinince tümü'ne düşüyor
await p.evaluate(id=>setActL(id),bId);await sleep(100);
await p.evaluate(()=>{document.querySelector('#ls [data-d]');const i=S.lists.findIndex(l=>l.id==S.actL);return i});
await p.evaluate(()=>{const b=[...document.querySelectorAll('#ls [data-d]')].find((x,i)=>S.lists[i].id==S.actL);b.click()});
await until(p,()=>S.lists.length==1);await sleep(200);
ok(await p.evaluate(()=>!S.actL),'etkin liste silinince otomatik Tümü oluyor');
ok(await p.evaluate(()=>document.querySelectorAll('#ls [data-act]').length==0),'tek liste kalınca seçici gizleniyor');
ok(errs.length==0,'konsol hatası yok',errs.join(' | '));
await b.close();srv.close();finish('liste')})().catch(e=>{console.log('HATA',e);process.exit(1)})
