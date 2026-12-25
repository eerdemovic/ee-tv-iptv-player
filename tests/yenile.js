// Açılış yenilemesi: 24 saatten yeni liste indirilmez; etkin olmayan liste yenilenince bellekteki liste yeniden yüklenmez.
const {ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
(async()=>{const ist=[];const srv=await startServer((u,q,r)=>{const m=/^\/(l\d)\.m3u$/.exec(u);if(!m)return;ist.push(m[1]);r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end('#EXTM3U\n'+[1,2,3].map(i=>`#EXTINF:-1 group-title="${m[1]}",${m[1]} Kanal ${i} s${ist.length}\nhttp://${m[1]}.test/live/u/p/${i}.ts\n`).join(''));return true});
const b=await browser(),{c,p,errs}=await openApp(b,srv.url);for(const l of ['l1','l2','l3']){await p.evaluate(([l,u])=>addUrl(l,u+l+'.m3u'),[l,srv.url]);await until(p,l=>itemsReady&&S.lists.some(x=>x.name==l)&&ITEMS.every(x=>x.g==l),l)}
const ac=async f=>{ist.length=0;await p.evaluate(f);await p.evaluate(()=>saveNow());await p.reload();await until(p,()=>typeof itemsReady!='undefined'&&itemsReady&&typeof refreshAll=='function');await p.evaluate(()=>{window._n=0;const o=loadItems;window.loadItems=()=>{_n++;return o()}})};
const bitti=()=>until(p,()=>S.lists.every(l=>Date.now()-l.t<36e5),null,25000);
await ac(()=>{const n=Date.now();S.actL=S.lists[2].id;S.lists.forEach((l,i)=>l.t=n-(i?23:25)*36e5)});await until(p,()=>Date.now()-S.lists[0].t<36e5,null,25000);await sleep(1500);
ok(ist.join()=='l1','yalnızca 24 saati geçen liste indiriliyor (23 saatlik olan bekliyor)',ist.join());ok(await p.evaluate(()=>_n)==0,'etkin olmayan liste yenilenince bellekteki liste yeniden yüklenmiyor');
ok(await p.evaluate(()=>ITEMS.every(x=>x.g=='l3')),'ekranda etkin liste duruyor');
await ac(()=>S.lists.forEach(l=>l.t=0));await bitti();await sleep(1500);
ok(ist.slice().sort().join()=='l1,l2,l3','süresi dolan üç liste de indiriliyor',ist.join());ok(await p.evaluate(()=>_n)==1,'üç liste yenilenirken etkin liste yalnızca bir kez yükleniyor',String(await p.evaluate(()=>_n)));
ok(await p.evaluate(()=>/s3$/.test(ITEMS[0].n)),'etkin listenin yeni içeriği ekrana geliyor',await p.evaluate(()=>ITEMS[0].n));
ok((await p.evaluate(()=>idb('get',S.lists[0].id))).every(x=>/s1$/.test(x.n)),'etkin olmayan listenin yeni içeriği de kaydedildi');
await ac(()=>{S.actL='*';S.lists.forEach(l=>l.t=0)});await bitti();await sleep(1500);ok(await p.evaluate(()=>_n==1&&ITEMS.length==9),'"Tümünü göster" açıkken de tek yükleme',String(await p.evaluate(()=>_n)));
ist.length=0;await p.evaluate(()=>{_n=0;return $('#bRef').onclick()});ok(ist.length==3&&await p.evaluate(()=>_n)==1,'"Şimdi güncelle" beklemeden bütün listeleri yeniliyor',ist.join());
await ac(()=>{S.actL=S.lists[0].id;S.lists[0].url=S.lists[0].url.replace('l1.m3u','yok.m3u');S.lists.forEach((l,i)=>l.t=i==1?0:Date.now())});await p.evaluate(()=>refresh(S.lists[0],true));ok(await p.evaluate(()=>ITEMS.length==3),'indirilemeyen liste eski içeriğini koruyor');
ok(!errs.length,'konsol hatası yok',errs.join(' | '));await b.close();srv.close();finish('yenile')})().catch(e=>{console.log('HATA',e);process.exit(1)});
