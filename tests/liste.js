// Çoklu liste: seçilen liste belleğe yüklenir (bellek korumalı), diğerleri kayıtlı kalır.
// S.actL: geçerli id → yalnızca o liste; '*' → tümü; boş/geçersiz → en son eklenen liste.
const {ROOT,ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
const A='#EXTM3U\n#EXTINF:-1 group-title="A",Kanal A1\nhttp://a.test/live/u/p/1.ts\n#EXTINF:-1 group-title="A",A Filmi\nhttp://a.test/movie/u/p/2.mp4\n';
const B='#EXTM3U\n#EXTINF:-1 group-title="B",Kanal B1\nhttp://b.test/live/u/p/9.ts\n#EXTINF:-1 group-title="B",B Filmi\nhttp://b.test/movie/u/p/8.mp4\n';
(async()=>{const srv=await startServer((u,q,r)=>{if(u=='/a.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(A);return true}if(u=='/b.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(B);return true}});
const b=await browser();const {c,p,errs}=await openApp(b,srv.url,{viewport:{width:1280,height:720},init:'window.AndroidBridge={isTv:()=>true,nvPlay(){},nvOk:()=>false,pairStart:()=>"",pairStop(){},pairReply(){}}'});
await until(p,()=>typeof addUrl=='function'&&!document.querySelector('#intro'));
await p.evaluate(u=>addUrl('A listesi',u),srv.url+'a.m3u');await until(p,()=>S.lists.length==1&&itemsReady);
await p.evaluate(u=>addUrl('B listesi',u),srv.url+'b.m3u');await until(p,()=>S.lists.length==2&&S.actL==S.lists[1].id&&itemsReady&&ITEMS.every(x=>x.li==S.lists[1].id));
const live=()=>p.evaluate(()=>{IX=buildIndex();return IX.live.all.map(x=>x.n).sort()});
// Yeni eklenen liste otomatik etkin; yalnızca onun öğeleri bellekte
ok(await p.evaluate(()=>S.actL==S.lists[1].id),'yeni eklenen liste otomatik etkin (S.actL)');
ok(JSON.stringify(await live())=='["Kanal B1"]','yalnızca etkin (yeni) listenin kanalı yüklü',JSON.stringify(await live()));
ok(await p.evaluate(()=>ITEMS.every(x=>x.li==S.actL)),'bellekte yalnızca etkin listenin öğeleri var');
// Listelerim panelini aç: 2 liste + "Tümünü göster" = 3 seçilebilir düğme
await p.evaluate(()=>{openDlg('menu');pushPg('lists')});await until(p,()=>document.querySelectorAll('#ls [data-act]').length==3);
ok(await p.evaluate(()=>document.querySelector('#ls [data-act="*"]')!=null),'"Tümünü göster" seçeneği var');
// A listesini seç → yalnızca A yüklenir
await p.evaluate(()=>document.querySelector(`#ls [data-act="${S.lists[0].id}"]`).click());
await until(p,()=>S.actL==S.lists[0].id&&ITEMS.length>0&&ITEMS.every(x=>x.li==S.lists[0].id),null,8000);
ok(JSON.stringify(await live())=='["Kanal A1"]','A seçilince yalnızca A listesinin kanalı görünüyor',JSON.stringify(await live()));
ok(await p.evaluate(()=>!!document.querySelector('#ls .lsel.act')&&/Aktif/.test(document.querySelector('#ls .lsel.act').textContent)),'etkin liste arayüzde ✓ Aktif ile işaretli');
// Arama da yalnızca etkin listeyi veriyor (ITEMS zaten sınırlı)
const sr=await p.evaluate(()=>{const r=[];for(const x of ITEMS){if(x.hid)continue;if(FOLD(dn(x)).includes('kanal'))r.push(dn(x))}return r.sort()});
ok(JSON.stringify(sr)=='["Kanal A1"]','arama da yalnızca etkin listeyi veriyor',JSON.stringify(sr));
// "Tümünü göster" → hepsi yüklenir
await p.evaluate(()=>document.querySelector('#ls [data-act="*"]').click());
await until(p,()=>S.actL=='*'&&ITEMS.length>=4,null,8000);
ok(JSON.stringify(await live())=='["Kanal A1","Kanal B1"]','Tümünü göster seçilince iki listenin kanalı da görünüyor',JSON.stringify(await live()));
// Etkin liste silinince kalan listeye düşüyor (boşa değil → bellek korunur)
await p.evaluate(()=>document.querySelector(`#ls [data-act="${S.lists[0].id}"]`).click());
await until(p,()=>S.actL==S.lists[0].id);
await p.evaluate(()=>{const b=[...document.querySelectorAll('#ls [data-d]')].find((x,i)=>S.lists[i].id==S.actL);b.click()});
await until(p,()=>S.lists.length==1&&S.actL==S.lists[0].id&&ITEMS.length>0&&ITEMS.every(x=>x.li==S.lists[0].id),null,8000);
ok(await p.evaluate(()=>S.actL==S.lists[0].id&&ITEMS.every(x=>x.li==S.lists[0].id)),'etkin liste silinince kalan listeye düşüyor');
ok(await p.evaluate(()=>document.querySelectorAll('#ls [data-act]').length==0),'tek liste kalınca seçici gizleniyor');
ok(errs.length==0,'konsol hatası yok',errs.join(' | '));
await b.close();srv.close();finish('liste')})().catch(e=>{console.log('HATA',e);process.exit(1)})
