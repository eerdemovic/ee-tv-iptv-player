// Faz 4: Watch Party temeli — yalnızca sahte aktarımla. Çalıştırma: node tests/watchparty.js
const {ok,finish,startServer,browser,openApp,until}=require('./lib');
const W=require('../watchparty.js');
// Sanal saatli sahte oynatıcı: oynarken konum hız × geçen süre kadar ilerler
function fakePlayer(hub,start=0){const P={pos:start,paused:true,r:1,last:hub.now,seeks:0,
  _t(){const n=hub.now;if(!P.paused)P.pos+=(n-P.last)/1000*P.r;P.last=n},
  position(){P._t();return P.pos},paused_(){return P.paused},play(){P._t();P.paused=false},pause(){P._t();P.paused=true},seek(t){P._t();P.pos=t;P.seeks++},rate(r){P._t();P.r=r},getRate(){return P.r}};
  P.paused=true;const api={position:()=>P.position(),paused:()=>{P._t();return P.paused},play:()=>P.play(),pause:()=>P.pause(),seek:t=>P.seek(t),rate:r=>P.rate(r),getRate:()=>P.r,_:P};return api}
const MOVIE={k:'movie',n:'Kurtlar Vadisi (2006)',u:'http://srv.example/movie/gizliKullanici/Parola123x/5.mp4',li:'L1',key:'L1:http://srv.example/movie/x'};
const CAT=[{k:'movie',n:'Kurtlar Vadisi (2006)',u:'http://diger.example/movie/a/b/9.mp4',key:'X:1'},{k:'movie',n:'Başka Film',u:'http://diger.example/m/2.mp4',key:'X:2'}];

// --- ContentIdentity
const id=W.identityOf(MOVIE);
ok(id.title=='Kurtlar Vadisi'&&id.year=='2006'&&!JSON.stringify(id).match(/http|gizli|Parola|L1/),'içerik kimliği yalnızca ad/yıl taşır (adres, hesap, liste yok)',JSON.stringify(id));
ok(W.matchIdentity(id,W.identityOf(CAT[0])).level=='exact','aynı ad+yıl → kesin eşleşme');
ok(W.matchIdentity(id,W.identityOf({k:'movie',n:'Kurtlar Vadisi'})).level=='likely','yıl yoksa → büyük olasılıkla');
ok(W.matchIdentity(id,W.identityOf({k:'movie',n:'Kurtlar Vadisi Pusu (2006)'})).level=='uncertain','benzer ad → belirsiz (onay gerekir)');
ok(W.matchIdentity(id,W.identityOf({k:'movie',n:'Kurtlar Vadisi (2010)'})).level=='none','farklı yıl → eşleşmez');
ok(W.matchIdentity(W.identityOf({k:'series',n:'Dizi',meta:{title:'Dizi',season:1,ep:2}}),W.identityOf({k:'series',n:'Dizi',meta:{title:'Dizi',season:1,ep:3}})).level=='none','farklı bölüm → eşleşmez');
ok(W.matchIdentity(W.identityOf({k:'live',n:'TRT 1 HD',id:'trt1.tr'}),W.identityOf({k:'live',n:'TRT1',id:'trt1.tr'})).level=='exact','canlı kanal tvg-id ile kesin eşleşir');
{const c=(n,id)=>W.identityOf({k:'live',n,id}),l=(a,b)=>W.matchIdentity(a,b).level;ok(l(c('TRT 1 HD','trt1.tr'),c('TRT1 FHD','TRT.1.HD.tr'))=='likely'&&l(c('TRT 1','a'),c('TRT 2','b'))!='likely'&&l(c('TRT 1','a'),c('TRT 2','b'))!='exact','yayıncılar farklı rehber kodu verse de aynı adlı kanal eşleşir, TRT 1 ile TRT 2 karışmaz');
const f=(n,y)=>({k:'movie',n,y}),R=(a,k)=>W.resolveLocal(W.identityOf(a),k).status;ok(R(f('Kum'),[f('Kum','1984'),f('Kum','2021')])=='confirm'&&R(f('Kum'),[f('Kum','2021')])=='ok'&&R(f('Kum','2021'),[f('Kum','1984'),f('Kum','2021')])=='ok','yıl bilinmiyor ve aynı adlı iki film varsa tahmin edilmez, sorulur')}

// --- Oda doğrulama
const room=W.createRoom('host1',1000);
ok(W.validateRoom(room).length==0,'yeni oda geçerli',JSON.stringify(W.validateRoom(room)));
ok(W.validateRoom(Object.assign({},room,{playbackState:'x',playbackPosition:-1})).length==2,'geçersiz durum/konum yakalanıyor');
ok(W.validateRoom(Object.assign({},room,{currentContent:{kind:'movie',title:'A',src:'http://x/y'}})).includes('gizli bilgi'),'odada adres varsa geçersiz');

// --- Saat farkı tahmini
const S=[[0,5050,5051,100],[200,5260,5261,320],[400,5900,5901,1400],[600,5652,5653,700]].map(a=>W.clockSample(...a));
const est=W.clockEstimate(S);
ok(Math.abs(est.offset-5000)<15,'saat farkı tahmini: gecikmeli örnek yok sayılır (≈5000 ms)',JSON.stringify(est));

// --- Kayma düzeltme kararları
const st={playbackState:'playing',playbackPosition:100,updatedAt:10000};
const a1=W.syncAction(st,{position:100.1},10000,0),a2=W.syncAction(st,{position:99},10000,0),a3=W.syncAction(st,{position:101},10000,0),a4=W.syncAction(st,{position:90},10000,0);
ok(a1.rate==1&&a1.seek==null,'küçük kayma (0,1 sn) → dokunma');
ok(a2.rate>1&&a2.rate<=1.1&&a2.seek==null,'1 sn geride → hızlan (atlama yok)',JSON.stringify(a2));
ok(a3.rate<1&&a3.rate>=.9&&a3.seek==null,'1 sn önde → yavaşla',JSON.stringify(a3));
ok(a4.seek==100&&a4.rate==1,'10 sn kayma → kontrollü atlama',JSON.stringify(a4));
ok(W.syncAction(st,{position:100},12000,0).expected==102,'oynarken beklenen konum geçen süreyle ilerler');

// --- Uçtan uca: ev sahibi + 2 konuk, gecikme/titreme/çift mesaj, konuk saati 5 sn ileri
const hub=new W.MockHub({latency:60,jitter:40,dup:.3,seed:11});
const mk=(uid,skew,cat,start)=>{const pl=fakePlayer(hub,start||0),evs=[];const m=new W.WatchPartyManager({transport:hub.connect(),userId:uid,player:pl,clock:()=>hub.now+skew,catalog:()=>cat,onEvent:e=>evs.push(e)});return{m,pl,evs}};
const H=mk('host',0,[]),G1=mk('g1',5000,CAT,0),G2=mk('g2',-3000,[{k:'movie',n:'Kurtlar Vadisi Pusu (2006)',key:'Y:1'}],0);
H.m.create();G1.m.join(H.m.room.roomId);G2.m.join(H.m.room.roomId);
for(let i=0;i<5;i++){hub.advance(200);G1.m.ping();G2.m.ping()}hub.advance(500);
ok(H.m.room.participants.length==3&&G1.m.room.hostId=='host','konuklar odaya katıldı, ev sahibini tanıyor',JSON.stringify(H.m.room.participants.map(p=>p.id)));
ok(Math.abs(G1.m.offset+5000)<60&&Math.abs(G2.m.offset-3000)<60,'konuk saat farkları tahmin edildi',JSON.stringify([G1.m.offset,G2.m.offset]));
H.m.load(MOVIE);hub.advance(400);
ok(G1.evs.some(e=>e.type=='content'&&e.item.key=='X:1'),'konuk 1: kendi listesinde kesin eşleşen içerik seçildi');
ok(G2.evs.some(e=>e.type=='confirm-needed')&&!G2.m.local,'konuk 2: belirsiz eşleşmede otomatik oynatma yok, onay isteniyor');
G2.m.confirmContent(true);
H.pl.play();H.m.play();hub.advance(300);
for(let i=0;i<40;i++){hub.advance(250);if(i%4==0){H.m.heartbeat()}G1.m.apply();G2.m.apply()}
const d1=Math.abs(G1.pl.position()-H.pl.position()),d2=Math.abs(G2.pl.position()-H.pl.position());
ok(d1<.3&&d2<.3,'oynatma sırasında konuklar ev sahibine 0,3 sn içinde yaklaştı',JSON.stringify({host:H.pl.position().toFixed(2),g1:G1.pl.position().toFixed(2),g2:G2.pl.position().toFixed(2)}));
H.m.seek(600);hub.advance(400);G1.m.apply();
ok(Math.abs(G1.pl.position()-600)<1&&G1.pl._.seeks>=1,'ev sahibi atlayınca konuk kontrollü atladı',G1.pl.position().toFixed(2));
H.pl.pause();H.m.pause();hub.advance(400);
ok(G1.pl.paused()&&G2.pl.paused(),'ev sahibi duraklatınca konuklar duraklar');
ok(G1.m.stats.dup>0,'çift gelen mesajlar ayıklandı ('+G1.m.stats.dup+')');

// --- Eski / sırası bozuk ve yetkisiz mesajlar
const before=G1.m.room.playbackState;const old={type:'play',roomId:H.m.room.roomId,senderId:'host',eventId:'ev_eski',seq:1,ts:hub.now,payload:{pos:0,at:hub.now}};
G1.m._recv(old);ok(G1.m.room.playbackState==before&&G1.m.stats.stale>=1,'eski sıra numaralı mesaj yok sayıldı');
G1.m._recv({type:'play',roomId:H.m.room.roomId,senderId:'g2',eventId:'ev_g2',seq:9999,ts:hub.now,payload:{pos:0,at:hub.now}});
ok(G1.m.room.playbackState==before&&G1.m.stats.rejected>=1,'konuktan gelen kontrol komutu reddedildi');
let thrown=false;try{G1.m.play()}catch(e){thrown=true}ok(thrown,'konuk oynat/duraklat gönderemez');

// --- Gizli bilgi asla aktarıma çıkmaz
ok(!hub.sent.some(m=>/http|gizliKullanici|Parola123x|srv\.example|"L1/.test(JSON.stringify(m))),'aktarımdan geçen hiçbir mesajda adres/hesap/liste bilgisi yok ('+hub.sent.length+' mesaj)');
let blocked=false;try{H.m._send('state',{note:'http://srv.example/get.php?username=a&password=b'})}catch(e){blocked=/gizli/.test(e.message)}
ok(blocked&&H.m.stats.blocked==1,'adres içeren mesaj gönderilmeden engellendi');
G1.m._recv({type:'state',roomId:H.m.room.roomId,senderId:'host',eventId:'ev_kotu',seq:99999,ts:hub.now,payload:{pos:1,at:hub.now,src:'http://x/y'}});
ok(G1.m.room.playbackPosition!=1,'adres içeren gelen mesaj uygulanmadı');

// --- Kayıplı ağ: %20 mesaj kaybında kalp atışlarıyla toparlanma
const hub2=new W.MockHub({latency:80,jitter:60,drop:.2,seed:3});
const mk2=(uid,skew,cat)=>{const pl=fakePlayer(hub2,0);return{m:new W.WatchPartyManager({transport:hub2.connect(),userId:uid,player:pl,clock:()=>hub2.now+skew,catalog:()=>cat}),pl}};
const H2=mk2('h',0,[]),G3=mk2('g',1500,CAT);H2.m.create();
for(let i=0;i<6&&!G3.m.room?.hostId;i++){G3.m.join(H2.m.room.roomId);hub2.advance(400)}
for(let i=0;i<6;i++){G3.m.ping();hub2.advance(300)}
H2.m.load(MOVIE);H2.pl.play();H2.m.play();
for(let i=0;i<80;i++){hub2.advance(250);if(i%4==0)H2.m.heartbeat();G3.m.apply()}
ok(G3.m.local&&Math.abs(G3.pl.position()-H2.pl.position())<.5,'%20 kayıplı ağda kalp atışlarıyla eşitlendi',JSON.stringify({h:H2.pl.position().toFixed(2),g:G3.pl.position().toFixed(2),local:!!G3.m.local}));
// --- Oynatıcı bağdaştırıcısı gerçek <video> üzerinde (uygulama sayfasında, uygulamaya bağlanmadan)
// --- Akıllı Takip: takılan konuk beklenir, herkes onun kaldığı saniyeden sürer
{const H=new W.MockHub({latency:50,jitter:20,seed:5}),O=[],mk=(id)=>{const pl=fakePlayer(H),m=new W.WatchPartyManager({transport:H.connect(),userId:id,player:pl,clock:()=>H.now,catalog:()=>CAT,onEvent:e=>O.push([id,e])});return{pl,m}},h=mk('h'),g=mk('g'),k=mk('k');
h.m.create();h.m.load(MOVIE);g.m.join(h.m.room.roomId);k.m.join(h.m.room.roomId);const ileri=(ms,f)=>{for(let t=0;t<ms;t+=250){H.advance(250);f&&f();g.m.apply();k.m.apply();h.m.bekle(['h','g','k']);if(H.now%1000==0)h.m.heartbeat()}};
ileri(1000);[h,g,k].forEach(x=>{x.m.stats.rejected=0});h.pl.play();h.m.play();ileri(8000);const yakin=(a,b,s)=>Math.abs(a.pl.position()-b.pl.position())<s;ok(yakin(h,g,.4)&&yakin(h,k,.4),'takip: başlangıçta üç kişi eşit');
ok(g.m.takildi()===false,'takip kapalıyken konuk bildirim göndermiyor');h.m.takip(true);ileri(300);ok(g.m.room.sf===true,'takip açılınca konuk öğreniyor');
// konuk takılır: oynatıcısı donar
const don=x=>{x.m.takili=true;x._p=x.pl.position();},tut=x=>()=>{x.pl._.pos=x._p;x.pl._.last=H.now};
const takil=(x)=>{don(x);ileri(3000,tut(x));x.m.takildi();ileri(500,tut(x))};
takil(g);const yer=g._p;ok(h.pl.paused()&&k.pl.paused()&&h.m.room.playbackState=='buffering','konuk takılınca ev sahibi ve diğer konuk bekliyor');ok(Math.abs(h.pl.position()-yer)<.3&&Math.abs(k.pl.position()-yer)<.3,'herkes takılanın kaldığı saniyeye dönüyor',[h.pl.position(),k.pl.position(),yer].map(x=>x.toFixed(2)).join(' '));ok(k.m.room.bk.join()=='g','kimin beklendiği herkese gidiyor');
g.m.hazir();ileri(1500);ok(!h.pl.paused()&&!g.pl.paused()&&!k.pl.paused()&&yakin(h,g,.5)&&g.pl.position()-yer<2.5&&!k.m.room.bk.length,'hazır olunca hep birlikte kaldığı yerden sürüyor',(g.pl.position()-yer).toFixed(2));
ileri(5000);takil(g);ileri(31000,tut(g));ok(!h.pl.paused()&&!k.pl.paused()&&O.some(([w,e])=>w=='h'&&e.type=='follow-end'&&e.why=='sure'),'30 saniye sonra takılan beklenmeden sürüyor');
g.m.takildi();ileri(500,tut(g));ok(!h.pl.paused(),'süresi dolan kişi hazır olmadan yeniden bekletemiyor');g.m.hazir();ileri(8000);
takil(g);ok(h.pl.paused(),'üçüncü takılma bekletiyor');h.m.devam();ileri(500,tut(g));ok(!h.pl.paused(),'ev sahibi beklemeden sürdürebiliyor');g.m.hazir();ileri(8000);takil(g);ok(!h.pl.paused(),'10 dakikada üç kez bekleten kişi artık bekletmiyor');g.m.hazir();ileri(8000);
takil(k);ok(h.pl.paused(),'başka kişinin hakkı ayrı');h.m.bekle(['h','g']);ok(!h.pl.paused(),'takılan kişi odadan çıkınca bekleme bitiyor');k.m.hazir();ileri(8000);
h.pl.pause();h.m.pause();ileri(500);k.m.takildi();ileri(500);ok(h.m.room.playbackState=='paused'&&!h.m.bekT,'ev sahibi duraklatmışken takılma bildirimi oynatmayı değiştirmiyor');k.m.hazir();h.pl.play();h.m.play();ileri(3000);
k.m._send('buf',{s:1,pos:1e9});ileri(300);ok(h.pl.position()<200,'saçma konum bildirimi ev sahibini atlatmıyor');k.m.hazir();ileri(1000);h.m.takip(false);ileri(1500);ok(g.m.room.sf===false&&!h.pl.paused(),'kapatınca herkes normale dönüyor');
ok([h,g,k].every(x=>!x.m.stats.blocked&&!x.m.stats.rejected),'takip mesajları gizli bilgi denetiminden geçiyor',JSON.stringify([h,g,k].map(x=>x.m.stats)))}

(async()=>{const srv=await startServer(()=>false);const b=await browser();
  try{const {p,errs}=await openApp(b,srv.url);await p.addScriptTag({path:require('path').join(__dirname,'..','watchparty.js')});
    await p.evaluate(u=>{const v=slots[0].v;v.muted=true;v.src=u+'fx/vod.mp4';window._A=EEWatchParty.videoAdapter(v);_A.play()},srv.url);
    await until(p,()=>slots[0].v.currentTime>0.5,null,15000);
    const r=await p.evaluate(async()=>{_A.seek(12);_A.rate(1.05);await new Promise(r=>setTimeout(r,600));const a={pos:_A.position(),rate:_A.getRate(),paused:_A.paused()};_A.pause();await new Promise(r=>setTimeout(r,200));a.after=_A.paused();return a});
    ok(r.pos>=12&&r.pos<14&&r.rate==1.05&&!r.paused&&r.after,'video bağdaştırıcısı: atla / hız / duraklat gerçek oynatıcıda çalışıyor',JSON.stringify(r));
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'video bağdaştırıcısı',e.message)}
  await b.close();srv.close();finish('watchparty')})();
