// TV'nin kendi oynatıcısı (arayüz tarafı). Android köprüsü taklit edilir; gerçek oynatıcı CI'da Android TV öykünücüsünde denenir.
// Çalıştırma: node tests/yerel.js
const fs=require('fs'),path=require('path'),{execFileSync}=require('child_process');
const {FIX,ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
(async()=>{
  const srv=await startServer(),b=await browser(),u=srv.url;
  if(!fs.existsSync(path.join(FIX,'r50.ts')))execFileSync('ffmpeg',['-y','-loglevel','error','-f','lavfi','-i','testsrc2=size=320x180:rate=50','-f','lavfi','-i','sine=frequency=440','-t','12','-c:v','libx264','-preset','ultrafast','-pix_fmt','yuv420p','-g','50','-c:a','aac','-f','mpegts',path.join(FIX,'r50.ts')]);
  const kopru=o=>{const st={r:60,m:[{id:1,r:60},{id:2,r:50}],alt:[],pref:-1};window._n=[];window._dm=[];window._i={};
    window.AndroidBridge={isTv:()=>o.tv!==0,dispInfo:()=>JSON.stringify(st),dispMode:id=>{_dm.push(id);st.r=id==2?50:60},playing:x=>{window._pl2=x}};
    if(o.nv!==0)Object.assign(AndroidBridge,{nvOk:()=>o.tv!==0,nvPlay:(id,url,opt)=>{_n.push(['play',id,url,JSON.parse(opt)]);_i={id,st:2,pw:true}},nvStop:()=>{_n.push(['stop']);_i={}},nvCmd:(c,v)=>_n.push([c,v]),nvInfo:()=>_i.id?JSON.stringify(_i):''})};
  const ac=async(o,nv)=>{const r=await openApp(b,u,{init:`(${kopru})(${JSON.stringify(o||{})})`,viewport:{width:960,height:540}});await until(r.p,()=>!document.querySelector('#intro'));if(nv)await r.p.evaluate(()=>{S.nv=1;S.hz='on'});return r};
  const cal=(p,url,k,key)=>p.evaluate(([url,k,key])=>{document.querySelectorAll('dialog[open]').forEach(d=>d.close());play({k,g:'Ulusal',n:'K',key,u:url})},[url,k||'live',key||'k'+url]);
  // yerel oynatıcı açılmış gibi davran
  const acil=(p,x)=>p.evaluate(x=>{const id=_n.filter(a=>a[0]=='play'&&a[3]).pop()[1];Object.assign(_i,{id,st:3,ok:true,w:1920,h:1080,pos:5,buf:6.5,n:500,dr:3,f:50,g:[20,20],c:'avc1.64002A',au:[{l:'tur',n:'',on:true},{l:'eng',n:'',on:false}]},x||{});onNv(id,'size',0);onNv(id,'tracks',0);onNv(id,'play',0);return id},x);
  const son=p=>p.evaluate(()=>_n.filter(a=>a[0]=='play'&&a[3]).pop());
  const X='http://ornek.test/live/kullanici/gizliparola/1.ts';
  try{
    // 1) Ayar yalnızca destekleyen Android TV'de görünür, kapalı gelir
    for(const [ad,o,g] of [['eski sürüm köprüsü',{nv:0},false],['telefon',{tv:0},false],['Android TV',{},true]]){const {c,p,errs}=await ac(o);
      const r=await p.evaluate(()=>{const o=document.querySelector('.mi[data-p=buf]');o.closest('dialog').showModal();o.click();return[!document.querySelector('#nvB').hidden,document.querySelector('#nvM').value,S.nv]});
      ok(r[0]===g,ad+': ayar '+(g?'görünüyor':'gizli'),r+'');ok(r[1]=='0'&&!r[2],ad+': kapalı geliyor');
      if(g){await p.evaluate(()=>document.querySelector('#nvM').focus());await p.keyboard.press('ArrowRight');ok(await p.evaluate(()=>S.nv===1),'kumandayla açılıyor')}
      ok(!errs.length,ad+': sayfa hatası yok',errs.join('|'));await c.close()}
    // 2) Kapalıyken ve film/dizide hiç devreye girmez
    {const {c,p}=await ac();await cal(p,u+'fx/r50.ts');await until(p,()=>V().readyState>2&&!V().paused,15000);ok(await p.evaluate(()=>!_n.length&&A().cands[A().ci].e=='ts'),'kapalıyken eski oynatıcı çalışıyor');
      await p.evaluate(()=>{S.nv=1});await cal(p,u+'fx/film.mp4','movie');await sleep(700);ok(await p.evaluate(()=>!_n.length),'filmde devreye girmiyor');await c.close()}
    // 3) Açılış, denetimler, kanal değiştirme, kapanış
    {const {c,p,errs}=await ac({},1);await cal(p,X);await until(p,()=>_n.length>0);let q=await son(p);
      ok(q[2]==X&&q[3].t===''&&q[3].vol===1&&q[3].fit===0,'adres ve ayarlar oynatıcıya veriliyor',JSON.stringify(q[3]));
      ok(await p.evaluate(()=>A().d.classList.contains('loading')&&!document.documentElement.classList.contains('nv')),'görüntü gelene kadar bekleme ekranı');
      await acil(p);await sleep(120);const r=await p.evaluate(()=>({l:A().d.classList.contains('loading'),nv:document.documentElement.classList.contains('nv'),bg:['body','#main','#stage','#grid','.slot'].map(x=>getComputedStyle(document.querySelector(x)).backgroundColor).join(),h:getComputedStyle(document.documentElement).backgroundColor,p:V().paused,w:V().videoWidth,b:bufAhead(V()),pl:window._pl2}));
      ok(!r.l&&r.nv,'görüntü gelince bekleme kalkıyor');ok(new Set((r.bg+','+r.h).replace(/, /g,' ').split(',')).size==1&&/ 0\)$/.test(r.h),'sayfa videonun üstünde saydam',r.bg);
      ok(!r.p&&r.w==1920&&Math.abs(r.b-6.5)<.01&&r.pl===true,'arayüz oynatma durumunu doğru görüyor',JSON.stringify(r));
      await p.evaluate(()=>{const id=NV.id;onNv(id,'fps',50.0)});await until(p,()=>RT.f==50,4000);ok(JSON.stringify(await p.evaluate(()=>_dm))=='[2]','50 fps yayında ekran 50 Hz\'e geçiyor');
      await p.evaluate(()=>{document.querySelector('#bPlay').click();onNv(NV.id,'pause',1)});await sleep(900);ok(await p.evaluate(()=>V().paused&&_n.some(x=>x[0]=='pause')&&!_n.some(x=>x[0]=='play'&&x.length==2)&&_pl2===false),'duraklatma çalışıyor, kendiliğinden sürmüyor');
      await p.evaluate(()=>{document.querySelector('#bPlay').click();onNv(NV.id,'play',0)});ok(await p.evaluate(()=>!V().paused&&_n.some(x=>x[0]=='play'&&x.length==2)),'devam ettirme çalışıyor');
      await p.evaluate(()=>{setVol(.4);setMute(true)});ok(await p.evaluate(()=>{const v=_n.filter(x=>x[0]=='vol').map(x=>x[1]);return v.includes(.4)&&v[v.length-1]===0}),'ses ayarı aktarılıyor');await p.evaluate(()=>setMute(false));
      await p.evaluate(()=>document.querySelector('#bAsp').click());ok(await p.evaluate(()=>_n.some(x=>x[0]=='fit'&&x[1]==1)),'görüntü oranı aktarılıyor');
      ok(await p.evaluate(()=>audList().length==2&&audList()[0].on),'ses parçaları listeleniyor');await p.evaluate(()=>setAud(A(),1,true));ok(await p.evaluate(()=>_n.some(x=>x[0]=='aud'&&x[1]==1)),'ses parçası seçiliyor');
      await p.evaluate(()=>document.querySelector('#bInf').click());await sleep(300);const t=await p.evaluate(()=>document.querySelector('#sInf').innerText);ok(/TV oynatıcısı/.test(t)&&/1920×1080/.test(t)&&/20 ms/.test(t)&&/3 \/ 500/.test(t),'yayın bilgisi yerel ölçümü gösteriyor',t.replace(/\n+/g,' '));await p.evaluate(()=>document.querySelector('#bInf').click());
      // bekleme → devam
      await p.evaluate(()=>{onNv(NV.id,'wait',0)});await sleep(1100);ok(await p.evaluate(()=>A().d.classList.contains('loading')),'uzayan beklemede simge çıkıyor');await p.evaluate(()=>onNv(NV.id,'play',0));ok(await p.evaluate(()=>!A().d.classList.contains('loading')),'yayın sürünce simge kalkıyor');
      // kanal değiştirme: eski yayının geç gelen olayları yok sayılır
      const e0=await p.evaluate(()=>NV.id);await cal(p,'http://ornek.test/live/kullanici/gizliparola/2.m3u8');await until(p,()=>_n.filter(x=>x[0]=='play'&&x.length>2).length==2);q=await son(p);ok(q[3].t=='hls','HLS yayını türüyle veriliyor');
      ok(await p.evaluate(()=>{const s=_n.map(x=>x[0]);return s.lastIndexOf('stop')<s.lastIndexOf('play')&&s.includes('stop')&&!document.documentElement.classList.contains('nv')}),'önce eski yayın kapanıyor, sayfa yeniden koyu');
      await p.evaluate(i=>{onNv(i,'play',0);onNv(i,'err','X')},e0);ok(await p.evaluate(()=>NV.rs==0&&A().ci==0&&A().nv==1),'eski yayının olayları yok sayılıyor');await acil(p);
      // arka plan
      await p.evaluate(()=>onBg());ok(await p.evaluate(()=>!A().nv&&_n[_n.length-1][0]=='stop'),'arka plana geçince bırakılıyor');await p.evaluate(()=>onFg());await until(p,()=>A().nv==1);await acil(p);
      const d=await p.evaluate(()=>devText());ok(/live exo 1920x1080p/.test(d)&&/oynatıcı TV/.test(d)&&/aralık 20-20/.test(d),'cihaz raporu oynatıcıyı bildiriyor');ok(!/kullanici|gizliparola|ornek\.test/.test(d),'raporda adres ve hesap yok');
      ok(await p.evaluate(()=>!Object.values(S.eng||{}).includes('exo')),'eski oynatıcının yöntem tercihi değişmiyor');
      await p.evaluate(()=>window.onBack());await p.evaluate(()=>window.onBack());await sleep(500);
      ok(await p.evaluate(()=>!document.documentElement.classList.contains('nv')&&!full&&!Object.keys(NVP).some(k=>slots[0].v.hasOwnProperty(k))&&slots[0].v.paused===true&&slots[0].v.volume==.4),'kapanınca her şey eski hâline dönüyor');
      ok(!errs.length,'yerel: sayfa hatası yok',errs.join('|'));await c.close()}
    // 4) Açılamayan yayın eski oynatıcıya kalır; aynı kanal 10 dakika yerel denenmez
    {const {c,p,errs}=await ac({},1);await cal(p,u+'fx/r50.ts');await until(p,()=>_n.length>0);await p.evaluate(()=>onNv(NV.id,'err','AUDIO_CODEC'));
      await until(p,()=>!A().nv&&V().readyState>2&&!V().paused,15000);ok(await p.evaluate(()=>A().cands[A().ci].e=='ts'&&V().videoWidth==320&&!document.documentElement.classList.contains('nv')),'çözülemeyen yayın eski oynatıcıyla açılıyor');
      const n=await p.evaluate(()=>_n.filter(x=>x[0]=='play').length);await cal(p,u+'fx/r50.ts');await until(p,()=>V().readyState>2&&!V().paused,15000);ok(await p.evaluate(()=>_n.filter(x=>x[0]=='play').length)==n,'aynı kanal yeniden yerel denenmiyor');
      ok(/son hata AUDIO_CODEC/.test(await p.evaluate(()=>devText())),'hata kodu raporda');ok(!errs.length,'geri dönüş: sayfa hatası yok',errs.join('|'));await c.close()}
    // 5) Oynarken kopan yayın: üç kez yerel yeniden bağlanır, sonra eski oynatıcı
    {const {c,p}=await ac({},1);await cal(p,u+'fx/r50.ts');for(let i=1;i<=4;i++){await until(p,i=>_n.filter(x=>x[0]=='play').length==i,i,8000);await acil(p);await p.evaluate(i=>onNv(NV.id,i%2?'end':'err','IO_NETWORK_CONNECTION_FAILED'),i)}
      await until(p,()=>!A().nv&&V().readyState>2,15000);ok(await p.evaluate(()=>_n.filter(x=>x[0]=='play').length==4&&A().cands[A().ci].e=='ts'),'üç yeniden bağlanmadan sonra eski oynatıcı');await c.close()}
    // 6) Çoklu ekrana geçince eski oynatıcı
    {const {c,p}=await ac({},1);await cal(p,u+'fx/r50.ts');await until(p,()=>_n.length>0);await acil(p);await p.evaluate(()=>document.querySelector('#bMulti').click());await until(p,()=>!A().nv&&V().readyState>2,15000);ok(await p.evaluate(()=>A().cands[A().ci].e=='ts'),'çoklu ekranda eski oynatıcı');await c.close()}
  }catch(e){ok(false,'beklenmeyen hata',e.stack||e.message)}
  await b.close();srv.close();finish('yerel');
})();
