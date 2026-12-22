// İçerik/yayından dönünce odak son açılan kartta kalır (kategori/üst sekmeye atlamaz)
const {ROOT,ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
let M='#EXTM3U\n';for(let i=1;i<=8;i++)M+=`#EXTINF:-1 group-title="Aksiyon" tvg-logo="",Film ${i}\nhttp://x.test/movie/u/p/${i}.mp4\n`;
for(let i=1;i<=8;i++)M+=`#EXTINF:-1 group-title="Haber",Kanal ${i}\nhttp://x.test/live/u/p/${i}.ts\n`;
(async()=>{const srv=await startServer((u,q,r)=>{if(u=='/m.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(M);return true}});
const b=await browser();const {c,p,errs}=await openApp(b,srv.url,{viewport:{width:1280,height:720},init:'window.AndroidBridge={isTv:()=>true,nvPlay(){},nvOk:()=>false,pairStart:()=>"",pairStop(){},pairReply(){}}'});
await until(p,()=>typeof addUrl=='function'&&!document.querySelector('#intro'));
await p.evaluate(u=>addUrl('L',u),srv.url+'m.m3u');await until(p,()=>S.lists.length==1&&itemsReady&&IX);
await p.evaluate(()=>goPage('movie'));await until(p,()=>document.querySelector('.page.on .cd[data-k]'));
ok(await p.evaluate(()=>TV===true),'TV modu etkin');
// Bir filmin kartını "açılmış" gibi işaretle (openItem detay açar; burada lastFoc/lastK'yı doğrudan kuruyoruz)
const K=await p.evaluate(()=>{const el=document.querySelector('.page.on .cd[data-k]');el.focus();lastFoc=el;lastK=el.dataset.k;return el.dataset.k});
// Oynatıcıdan dönüş: sayfa yeniden çizilir, eski kart DOM'dan düşer
await p.evaluate(()=>renderPage(PG,true));
ok(await p.evaluate(()=>!(lastFoc&&document.contains(lastFoc))),'yeniden çizimden sonra eski kart DOM dışı (hata senaryosu)');
// Dönüş odağı: son açılan içeriğin kartına
await p.evaluate(()=>focusLast());
ok(await p.evaluate(()=>{const a=document.activeElement;return a&&a.dataset&&a.dataset.k==lastK},'K'),'odak son açılan içeriğin kartına döndü');
ok(await p.evaluate(()=>{const a=document.activeElement;return a&&(a.classList.contains('cd')||a.classList.contains('kc'))&&!a.classList.contains('chip')},'K'),'odak kategori/çip değil içerik kartında');
// Kartı olmayan durumda sayfaya düşer (çökme yok)
await p.evaluate(()=>{lastFoc=null;lastK='yok:yok';focusLast()});
ok(await p.evaluate(()=>!!document.activeElement),'kart bulunamazsa güvenle sayfaya odaklanır');
ok(errs.length==0,'konsol hatası yok',errs.join(' | '));
await b.close();srv.close();finish('odak')})().catch(e=>{console.log('HATA',e);process.exit(1)})
