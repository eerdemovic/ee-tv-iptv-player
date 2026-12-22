// Ekran hızı (Hz) uydurma ve TV'de seçim kutuları. Çalıştırma: node tests/ekran.js
const fs=require('fs'),path=require('path'),{execFileSync}=require('child_process');
const {FIX,ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
(async()=>{
  const srv=await startServer(),b=await browser(),u=srv.url;
  for(const [ad,r] of [['r25','25'],['r50','50'],['r30','30000/1001']])if(!fs.existsSync(path.join(FIX,ad+'.ts')))execFileSync('ffmpeg',['-y','-loglevel','error','-f','lavfi','-i','testsrc2=size=320x180:rate='+r,'-f','lavfi','-i','sine=frequency=440','-t','12','-c:v','libx264','-preset','ultrafast','-pix_fmt','yuv420p','-g','50','-c:a','aac','-f','mpegts',path.join(FIX,ad+'.ts')]);
  // Sahte TV ekranı: mod isteği gelince gerçek cihaz gibi geçerli hız değişir
  const tv=o=>{const st={r:o.r,m:o.m.map((r,i)=>({id:i+1,r})),alt:o.alt||[],pref:o.pref==null?-1:o.pref};window._dm=[];window.AndroidBridge={isTv:()=>true,dispInfo:()=>JSON.stringify(st),dispMode:id=>{window._dm.push(id);st.r=id?st.m[id-1].r:o.r}}};
  const cal=(p,x)=>p.evaluate(x=>{document.querySelectorAll('dialog[open]').forEach(d=>d.close());play({k:'live',g:'Ulusal',n:'K',key:'k'+x,u:x})},x);
  const ac=async(o,hz)=>{const r=await openApp(b,u,{init:`(${tv})(${JSON.stringify(o)})`,viewport:{width:960,height:540}});await until(r.p,()=>!document.querySelector('#intro'));if(hz)await r.p.evaluate(h=>{S.hz=h},hz);return r};
  try{
    // 1) Mod seçimi (saf hesap)
    {const {c,p,errs}=await ac({r:60,m:[60]});
      const s=(r,m,f)=>p.evaluate(([r,m,f])=>{const x=hzPick({r,m:m.map((r,i)=>({id:i+1,r}))},f);return x?x.r:null},[r,m,f]);
      ok(await s(60,[60,50],50)==50,'60 Hz ekran + 50 fps → 50 Hz');ok(await s(60,[60,50,25],25)==50,'25 fps için 25 Hz yerine 50 Hz seçiliyor');
      ok(await s(60,[60,50],30)===null&&await s(59.94,[59.94,50],29.97)===null,'uyan ekrana dokunulmuyor');ok(await s(50,[60,50],60)==60,'60 fps yayında 60 Hz\'e dönülüyor');
      ok(await s(60,[60],50)===null,'desteklenmeyen hız istenmiyor');ok(await s(60,[60,24,23.976],23.976)==23.976,'film hızında en yakın mod');
      ok(!errs.length,'hesap: sayfa hatası yok',errs.join('|'));await c.close()}
    // 2) Gerçek yayınla ölçüm ve geçiş
    for(const [ad,o,hz,f,fps,bek] of [['Her zaman, 50 fps',{r:60,m:[60,50]},'on','r50',50,[2]],['Her zaman, 25 fps',{r:60,m:[60,50]},'on','r25',25,[2]],['Her zaman, 29,97 fps',{r:59.94,m:[59.94,50]},'on','r30',29.97,[]],
      ['Otomatik, kesintisiz destekli',{r:60,m:[60,50],alt:[50],pref:1},'','r50',50,[2]],['Otomatik, kesintili',{r:60,m:[60,50],pref:1},'','r50',50,[]],['Kapalı',{r:60,m:[60,50],alt:[50]},'off','r50',50,[]]]){
      const {c,p,errs}=await ac(o,hz);await cal(p,u+'fx/'+f+'.ts');await until(p,()=>RT.f>0,15000).catch(()=>{});await sleep(150);
      const x=await p.evaluate(()=>({f:RT.f,d:window._dm,t:document.querySelector('#toast').textContent,tip:!!S.hzTip}));
      ok(x.f==fps,ad+': yayın hızı doğru ölçülüyor',x.f+'');ok(JSON.stringify(x.d)==JSON.stringify(bek),ad+': ekran isteği '+(bek.length?'bir kez':'yok'),JSON.stringify(x.d));
      if(ad=='Otomatik, kesintili')ok(x.tip&&/Ekran hızı/.test(x.t),'uyumsuz ekranda bir kez yol gösteriliyor',x.t);
      if(ad=='Her zaman, 50 fps'){await p.evaluate(()=>document.querySelector('#bInf').click());await sleep(2600);const t=await p.evaluate(()=>document.querySelector('#sInf').innerText.replace(/\n+/g,' '));const rv=await p.evaluate(()=>'requestVideoFrameCallback' in HTMLVideoElement.prototype);ok(/50 fps/.test(t)&&/50 Hz/.test(t)&&(!rv||/\d+ ms/.test(t)),'bilgi paneli gerçek ekran hızını gösteriyor',t);
        await p.evaluate(()=>stopAll());await sleep(100);ok(JSON.stringify(await p.evaluate(()=>window._dm))=='[2]','kapanınca 50 Hz\'de kalıyor, gereksiz ekran geçişi yok')}
      ok(!errs.length,ad+': sayfa hatası yok',errs.join('|'));await c.close()}
    // 3) Seçim kutuları kumandayla
    {const {c,p,errs}=await ac({r:60,m:[60,50]});await p.evaluate(()=>{const o=document.querySelector('.mi[data-p=buf]');o.closest('dialog').showModal();o.click()});await sleep(200);ok(await p.evaluate(()=>document.activeElement.id=='perfM'),'ayar sayfası ilk seçeneğe odaklanıyor');
      const od=()=>p.evaluate(()=>document.activeElement.id),val=()=>p.evaluate(()=>[document.querySelector('#qCap').value,String(S.qcap||0)].join()),odak=()=>p.evaluate(()=>document.querySelector('#qCap').focus()),bas=async k=>{await p.keyboard.press(k);await sleep(300)};
      await odak();await bas('ArrowRight');ok(await od()=='qCap'&&await val()=='1080,1080','sağ tuş değeri değiştiriyor ve kaydediyor',await val());await bas('ArrowLeft');ok(await val()=='0,0','sol tuş geri alıyor',await val());await bas('ArrowLeft');ok(await od()=='qCap'&&await val()=='0,0','ilk seçenekte sol tuş başka yere atlamıyor');
      await bas('Enter');ok(await p.evaluate(()=>SD.open&&document.activeElement.classList.contains('on')&&/Azami/.test(SD.textContent)),'TAMAM listeyi açıyor, seçili değer odakta');
      await bas('ArrowDown');await bas('ArrowDown');await bas('Enter');ok(await val()=='720,720'&&await od()=='qCap'&&await p.evaluate(()=>!SD.open&&document.querySelector('#dlg').open),'listeden seçim uygulanıyor, odak ayara dönüyor',await val());
      await bas('Enter');await p.evaluate(()=>window.onBack());await sleep(100);ok(await val()=='720,720'&&await p.evaluate(()=>!SD.open&&document.querySelector('#dlg').open),'GERİ yalnızca listeyi kapatıyor');
      await odak();await bas('ArrowDown');ok(await od()!='qCap','aşağı tuşu sonraki ayara geçiyor');
      ok(await p.evaluate(()=>!document.querySelector('#hzB').hidden&&/60 Hz/.test(document.querySelector('#hzN').textContent)),'ekran hızı ayarı TV\'de görünüyor');
      await p.evaluate(()=>document.querySelector('#hzM').focus());await bas('ArrowRight');ok(await p.evaluate(()=>S.hz=='on'),'ekran hızı kumandayla seçiliyor');
      ok(!errs.length,'seçim: sayfa hatası yok',errs.join('|'));await c.close()}
    // 4) Cihaz bilgisi raporu: ölçümler var, hesap/adres/kanal adı yok, tek tuşla gidiyor
    {const c=await b.newContext({locale:'tr-TR',viewport:{width:960,height:540}}),p=await c.newPage(),errs=[],gelen=[];p.on('pageerror',e=>errs.push(e.message));let cevap=200;
      await p.route(x=>x.pathname=='/'||x.pathname.endsWith('/index.html'),async r=>{const y=await r.fetch();await r.fulfill({response:y,body:(await y.text()).replace("REPORT='__REPORT__'","REPORT='https://rapor.test/x'")})});
      await p.route('https://rapor.test/**',r=>{return r.fulfill({status:cevap,headers:{'access-control-allow-origin':'*'},body:'ok'})});
      await p.addInitScript(`(${tv})({r:60,m:[60,50],pref:1});AndroidBridge.devInfo=()=>JSON.stringify({dev:'Marka Model',os:'12 (31)',soc:'Yonga X',abi:'armeabi-v7a',wv:'120.0.1',ram:1900,free:600,low:false,vc:['OMX.x.avc 1080p50+ 4K50-']})`);
      // gövde sayfa içinden yakalanır: eski motorda test aracı gönderilen metni göremiyor
      await p.exposeFunction('_gelen',x=>{gelen.push(JSON.parse(x))});await p.addInitScript(()=>{const f=window.fetch;window.fetch=(a,o)=>{if(/rapor\.test/.test(a))window._gelen(o.body);return f(a,o)}});
      await p.goto(u);await until(p,()=>typeof play=='function'&&!document.querySelector('#intro'));
      await p.evaluate(x=>{document.querySelectorAll('dialog[open]').forEach(d=>d.close());play({k:'live',g:'G',n:'GizliKanal',key:'g1',u:x+'fx/r50.ts?username=ali&password=sifre123'})},u);await until(p,()=>RT.f>0);ok(await until(p,()=>RT.d0>=0&&RT.pf,null,14000).then(()=>true,()=>false),'ritim, ekran geçişinden sonra yeniden ölçülüyor');await sleep(300);await p.evaluate(()=>{logErr('http://sunucu.test/live/ali/sifre123/5.ts açılmadı');stopAll()});
      await p.evaluate(()=>{const o=document.querySelector('.mi[data-act=dev]');o.closest('dialog').showModal();o.click()});await sleep(300);
      ok(await p.evaluate(()=>document.querySelector('#dv').open&&document.activeElement.id=='dvK'),'rapor penceresi açılıyor, sorun seçimi odakta');await p.keyboard.press('ArrowRight');await sleep(100);
      const g=await p.evaluate(()=>{const e=document.querySelector('#dvGo').getBoundingClientRect(),d=document.querySelector('#dv').getBoundingClientRect();return e.bottom<=innerHeight&&d.bottom<=innerHeight+1});ok(g,'TV ekranında Gönder düğmesi görünür');
      await p.evaluate(()=>document.querySelector('#dvGo').click());await until(p,()=>!document.querySelector('#dv').open,null,6000);const m=(gelen[0]||{}).m||'';console.log(m);
      ok(gelen.length==1&&/^#cihaz #acilmiyor\nRapor [A-Z2-9]{4} /.test(m)&&m.length<=1480,'rapor bir kez, kodla gidiyor',m.length+'');
      ok(/Marka Model/.test(m)&&/1080p50\+/.test(m)&&/60 Hz \[60 50\]/.test(m)&&/live ts 320x180p 50 fps/.test(m)&&/(aralık|sayfa) \d+-\d+ ms/.test(m),'cihaz, çözücü, ekran ve son yayın ölçümleri raporda');ok(/sayfa \d+-\d+ ms/.test(m)&&/\(ilk 10 sn: \d+\)/.test(m),'raporda geçiş sonrası ritim ve kare kaybı var',m.split('\n').filter(x=>/^Yayın 1/.test(x))[0]);
      ok(!/sifre123|ali\b|sunucu\.test|GizliKanal|127\.0\.0\.1|localhost/.test(JSON.stringify(gelen)),'raporda adres, kullanıcı adı, şifre ve kanal adı yok');
      ok(await p.evaluate(()=>!document.querySelector('#dv').open&&/Rapor kodun: [A-Z2-9]{4}/.test(document.querySelector('#toast').textContent)),'gönderince rapor kodu gösteriliyor');
      await p.evaluate(()=>{openDv();document.querySelector('#dvGo').click()});await sleep(200);ok(gelen.length==1&&await p.evaluate(()=>/biraz bekle/.test(document.querySelector('#dvS').textContent)),'art arda gönderim sınırlanıyor');
      cevap=500;await p.evaluate(()=>{S.rpT=0;Object.defineProperty(navigator,'clipboard',{get:()=>({writeText:async()=>{}}),configurable:true});document.querySelector('#dvGo').click()});await sleep(400);ok(await p.evaluate(()=>document.querySelector('#dv').open&&/kopyalandı/.test(document.querySelector('#dvS').textContent)&&!document.querySelector('#dvGo').disabled),'gönderilemezse Telegram yolu öneriliyor');
      await p.evaluate(()=>{S.rpT=0;Object.defineProperty(navigator,'clipboard',{get:()=>undefined,configurable:true});document.execCommand=()=>false;document.querySelector('#dvGo').click()});await sleep(400);ok(await p.evaluate(()=>/^Gönderilemedi/.test(document.querySelector('#dvS').textContent)),'pano yoksa "kopyalandı" denmiyor');
      ok(!errs.length,'rapor: sayfa hatası yok',errs.join('|'));await c.close()}
    {const {c,p,errs}=await openApp(b,u,{});await until(p,()=>!document.querySelector('#intro'));ok(await p.evaluate(()=>{hzNote();return document.querySelector('#hzB').hidden}),'TV dışında ekran hızı ayarı gizli');ok(!errs.length,'masaüstü: sayfa hatası yok',errs.join('|'));await c.close()}
  }catch(e){ok(false,'beklenmeyen hata',e.message)}
  await b.close();srv.close&&srv.close();finish('ekran');
})();
