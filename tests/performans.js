// Liste işleyen Worker boşta kapanır (belleği bırakır), yeni işte yeniden açılır; A-Z sıralaması Türkçe ve doğru kalır.
const {ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
const L=(a,n)=>'#EXTM3U\n'+Array.from({length:n},(_,i)=>`#EXTINF:-1 group-title="${a}",${a} Filmi ${i}\nhttp://${a}.test/movie/u/p/${i}.mp4\n`).join('');
const z=t=>new Date(t).toISOString().replace(/\D/g,'').slice(0,14)+' +0000';
(async()=>{const srv=await startServer((u,q,r)=>{const g=(t,b)=>{r.writeHead(200,{'content-type':t});r.end(b);return true};
if(u=='/bos.m3u')return g('audio/x-mpegurl','#EXTM3U\n');
if(u=='/epg.xml')return g('application/xml',`<tv><programme start="${z(Date.now()-6e5)}" stop="${z(Date.now()+6e5)}" channel="k1"><title>Haber &amp; Spor</title></programme></tv>`)});
const b=await browser(),{p,errs}=await openApp(b,srv.url,{init:"(()=>{const O=window.Worker;window._ac=0;window._ka=0;window.Worker=class extends O{constructor(...a){super(...a);window._ac++}terminate(){window._ka++;super.terminate()}}})()"});
const w=()=>p.evaluate(()=>({acik:!!W,ac:_ac,ka:_ka}));
await p.evaluate(t=>ingest({text:t},'A',{}),L('a',50));
ok((await w()).acik,'iş biter bitmez Worker kapanmıyor (art arda işler için hazır)');
ok(await until(p,()=>!W,null,12000),'Worker boşta kalınca kapanıyor');let s=await w();ok(s.ac==1&&s.ka==1,'bir kez açılıp bir kez kapandı',JSON.stringify(s));
await p.evaluate(t=>ingest({text:t},'B',{}),L('b',70));s=await w();
ok(s.ac==2&&await p.evaluate(()=>S.lists.length==2&&ITEMS.length==70),'kapandıktan sonra eklenen liste sorunsuz yükleniyor',JSON.stringify(s));
// Bekleme süresi dolmadan gelen iş: zamanlayıcı süren işi kesmemeli
await sleep(2500);const uz=await p.evaluate(async([t,u])=>{const r=await Promise.all([work({text:t,lid:'x1'}),work({text:t,lid:'x2'}),work({epg:u,h:'x',...epgIs(),ids:null})]);return[r[0].n,r[1].n,r[2].ids.join()+':'+r[2].y]},[L('c',20000),srv.url+'epg.xml']);
ok(uz[0]==20000&&uz[1]==20000&&uz[2]=='k1:Haber & Spor','aynı anda gelen iki liste ve rehber eksiksiz tamamlanıyor',JSON.stringify(uz));
const ha=await p.evaluate(async u=>{const n=S.lists.length;await ingest({url:u},'Boş',{});return S.lists.length==n},srv.url+'bos.m3u');ok(ha,'boş liste reddediliyor');
ok(await until(p,()=>!W,null,12000),'hatalı işten sonra da Worker kapanıyor');
await p.evaluate(()=>{ITEMS=[];MAP=new Map()});await p.evaluate(()=>loadItems());ok(await p.evaluate(()=>ITEMS.length==70),'Worker kapalıyken kayıtlı liste okunabiliyor');
const r=await p.evaluate(()=>{const N=['Zor','çilek','Cam','Çam','Işık','İnci','ırmak','iz','Şeker','Su','Öz','Oz','Ğ','G','Ürün','Un','2 Film','10 Film','âlem','Alem'];const A=N.map((n,i)=>({k:'movie',n,key:'s'+i,g:'x'}));openGrid('t',A);$('#gSort').value='az';gridShow();const o=VGS.gGrid.items.map(x=>dn(x)),e=A.map(x=>dn(x)).sort((a,b)=>a.localeCompare(b,'tr'));return{o,e,ilk:A[0].n}});
ok(JSON.stringify(r.o)==JSON.stringify(r.e),'A-Z sırası önceki sıralamayla birebir aynı (Türkçe harfler dahil)',r.o.join(','));ok(r.ilk=='Zor','sıralama asıl listeyi bozmuyor');
ok(errs.length==0,'konsol hatası yok',errs.join(' | '));await b.close();srv.close();finish('performans')})().catch(e=>{console.log('HATA',e);process.exit(1)});
