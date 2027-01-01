// Masaüstü uygulamasını gerçekten açıp dener (CI'da derlenen .exe ile, gerçek Windows'ta).
// Çalıştırma: node tests/windows.js <Otagora.exe>   ya da   node tests/windows.js <electron> <desktop klasörü>
process.env.FIX_AZ='1';const {_electron}=require('playwright');const fs=require('fs'),os=require('os'),path=require('path');const {ok,finish,startServer,sleep,FIX}=require('./lib');
const exe=path.resolve(process.argv[2]),dir=process.argv[3]?[path.resolve(process.argv[3])]:[],lin=process.platform=='linux'?['--no-sandbox']:[];
// Windows'ta ayar klasörü ortam değişkeniyle taşınamıyor; gerçek yeri uygulamadan öğrenilir ve her bölüm temiz ayarla başlar
let UD='';const cfg=()=>{if(UD)fs.rmSync(path.join(UD,'gpu.json'),{force:true});return fs.mkdtempSync(path.join(os.tmpdir(),'eetv-'))};
(async()=>{const srv=await startServer();if(!fs.existsSync(path.join(FIX,'r50.ts')))require('child_process').execFileSync('ffmpeg',['-y','-loglevel','error','-f','lavfi','-i','testsrc2=size=1280x720:rate=50','-f','lavfi','-i','sine=frequency=440','-t','12','-c:v','libx264','-preset','ultrafast','-pix_fmt','yuv420p','-g','50','-c:a','aac','-f','mpegts',path.join(FIX,'r50.ts')]);
  const ac=async H=>{const a=await _electron.launch({executablePath:exe,args:[...lin,...dir],timeout:60000,env:{...process.env,APPDATA:H,XDG_CONFIG_HOME:H}}),w=await a.firstWindow(),er=[];UD=await a.evaluate(({app})=>app.getPath('userData'));w.on('pageerror',e=>er.push(e.message));w.setDefaultTimeout(20000);return{a,w,er,H}};
  const bek=async(w,f,ms,x)=>{const t0=Date.now();while(Date.now()-t0<ms){try{if(await w.evaluate(f,x))return true}catch(e){}await sleep(200)}return false};
  const hazir=w=>bek(w,()=>typeof play=='function'&&!document.querySelector('#intro'),25000);
  const oyna=async w=>{await w.evaluate(u=>{document.querySelectorAll('dialog[open]').forEach(d=>d.close());play({k:'live',g:'G',n:'K',key:'k1',u:u+'fx/r50.ts'})},srv.url);return bek(w,()=>A().v.currentTime>1.5&&A().v.videoWidth>0,20000)};
  const ayar=()=>{try{return JSON.parse(fs.readFileSync(path.join(UD,'gpu.json'),'utf8'))}catch(e){return null}},yaz=o=>fs.writeFileSync(path.join(UD,'gpu.json'),JSON.stringify(o));
  const B=process.env.BOLUM||'1356';   // bölümler tek tek de çalıştırılabilir: BOLUM=3 node tests/windows.js …
  // 1) Normal açılış, oynatma, rapor
  if(B.includes('1')){const s=await ac(cfg());ok(await hazir(s.w),'uygulama açılıyor');ok(path.basename(UD)=='ee-tv','ayar klasörü eski sürümlerle aynı',UD);ok(await s.w.evaluate(()=>PLAT=='desktop'&&!!EEDesktop.gpu),'masaüstü köprüsü hazır');
    ok(await oyna(s.w),'50 fps yayın oynuyor');ok(await bek(s.w,()=>RT.f==50,9000),'50 fps ölçülüyor',String(await s.w.evaluate(()=>RT.f)));
    ok(await s.w.evaluate(()=>EEDesktop.notify('Deneme','Metin').then(r=>typeof r=='boolean')),'masaüstü bildirimi köprüsü çalışıyor');
    const g=await s.w.evaluate(()=>EEDesktop.gpu());console.log('BILGI '+JSON.stringify(g));ok(g.m=='auto'&&g.a=='auto'&&g.c==0,'ekran kartı ayarı otomatik',JSON.stringify(g));
    await s.w.evaluate(()=>{openDv()});await sleep(2500);const r=await s.w.evaluate(()=>devText());ok(/Sürücü: .*Windows .*mod auto/.test(r),'raporda sürücü ve Windows sürümü var');ok(r.length<=1400&&!r.includes('127.0.0.1'),'raporda yayın adresi yok');console.log(r.split('\n').filter(x=>/^(GPU|Sürücü|Ekran|Yayın 1)/.test(x)).join('\n'));
    await s.w.evaluate(()=>{document.querySelectorAll('dialog[open]').forEach(d=>d.close());openDlg('main');pushPg('other');pushPg('buf')});await sleep(300);ok(await s.w.evaluate(()=>document.querySelector('#gpB').offsetHeight>0&&document.querySelector('#gpR').hidden),'ayarlarda ekran kartı bölümü görünüyor');if(process.env.SS)await s.w.screenshot({path:process.env.SS});
    await s.w.selectOption('#gpM','ovl');await sleep(400);ok(await s.w.evaluate(()=>!document.querySelector('#gpN').hidden),'yeniden açma notu çıkıyor');ok((ayar()||{}).m=='ovl','seçim dosyaya kaydediliyor');ok(!s.er.length,'sayfa hatası yok',s.er.join('|'));await s.a.close();
    // 2) Seçilen modlar yeniden açılışta etkin
    for(const m of ['ovl','soft']){yaz({...ayar(),m});const q=await ac(s.H);const h=await hazir(q.w),i=h&&await q.w.evaluate(()=>EEDesktop.gpu());ok(h&&i.a==m,m+' modu yeniden açılışta etkin',JSON.stringify(i));ok(await oyna(q.w),m+' modunda yayın oynuyor');ok(!q.er.length,m+' modunda sayfa hatası yok',q.er.join('|'));await q.a.close()}}
  // 3) Sürücü çökmesi
  if(B.includes('3')){const s=await ac(cfg());await hazir(s.w);await oyna(s.w);const cok=()=>s.a.evaluate(({BrowserWindow})=>new Promise(r=>{const x=new BrowserWindow({show:false});x.loadURL('chrome://gpucrash').catch(()=>{});setTimeout(()=>{try{x.destroy()}catch(e){}r()},2500)}));
    await cok();ok((ayar()||{}).l==0,'tek çökmede ayar değişmiyor');await cok();ok((ayar()||{}).l==1,'iki çökmede sonraki açılış için güvenli basamak',JSON.stringify(ayar()));
    ok(await s.w.evaluate(()=>document.body.innerText.length>0),'pencere çökmeden sonra yaşıyor');ok(await oyna(s.w),'çökmeden sonra yayın yeniden açılıyor');await s.a.close();
    const q=await ac(s.H);await hazir(q.w);const i=await q.w.evaluate(()=>EEDesktop.gpu());ok(i.m=='auto'&&i.a=='ovl','sonraki açılış kendiliğinden titreme önleyici modda',JSON.stringify(i));
    // 4) Sayfa sürecinin çökmesi
    await q.a.evaluate(({BrowserWindow})=>{BrowserWindow.getAllWindows()[0].webContents.forcefullyCrashRenderer()});let y=false;for(let n=0;n<40&&!y;n++){await sleep(300);y=await q.a.evaluate(({BrowserWindow})=>Promise.race([BrowserWindow.getAllWindows()[0].webContents.executeJavaScript('typeof play=="function"').catch(()=>false),new Promise(r=>setTimeout(()=>r(false),1000))])).catch(()=>false)}ok(y,'sayfa süreci çökünce uygulama kendini yeniden yüklüyor');await q.a.close()}
  // 5) Açılamayan sürücü: iki açılış pencere gelmeden kesilirse güvenli mod
  if(B.includes('5')){const H=cfg(),s=await ac(H);await hazir(s.w);await s.a.close();ok(ayar().n==0,'düzgün kapanış sayacı sıfırlıyor',JSON.stringify(ayar()));yaz({m:'auto',l:0,n:2});const q=await ac(H);await hazir(q.w);const i=await q.w.evaluate(()=>EEDesktop.gpu());ok(i.a=='soft','iki başarısız açılıştan sonra güvenli mod',JSON.stringify(i));await q.a.close()}
  // 6) Arka planda çalışma (varsayılan açık)
  if(B.includes('6')){const H=cfg();fs.rmSync(path.join(UD||H,'arka.json'),{force:true});const s=await ac(H);await hazir(s.w);const bel=()=>s.a.evaluate(({app})=>app.getAppMetrics().map(m=>m.type+' '+Math.round((m.memory.privateBytes||m.memory.workingSetSize)/1024)).join(', '));
    const gor=()=>s.a.evaluate(({BrowserWindow})=>BrowserWindow.getAllWindows()[0].isVisible()),kapat=()=>s.a.evaluate(({BrowserWindow})=>{BrowserWindow.getAllWindows()[0].close()});
    ok(await oyna(s.w),'yayın oynuyor');const m1=await bel();await kapat();await sleep(6000);
    ok(!await gor()&&await bek(s.w,()=>ARKA&&!cur&&!full&&!document.querySelector('#intro'),15000),'pencere kapanınca arka planda bekliyor, yayın kapanıyor');const m2=await bel();console.log('BILGI bellek (MB) yayın açıkken: '+m1+' | arka planda: '+m2);
    const cp=require('child_process').spawn(exe,[...lin,...dir],{env:{...process.env,APPDATA:H,XDG_CONFIG_HOME:H},stdio:'ignore'});let g=false;for(let n=0;n<60&&!g;n++){await sleep(250);g=await gor()}ok(g,'uygulama simgesine yeniden basınca pencere geri geliyor');cp.on('error',()=>{});
    ok(await bek(s.w,()=>!ARKA,5000)&&await oyna(s.w),'geri gelince yayın açılıyor');
    const r=await s.w.evaluate(()=>EEDesktop.bgSet('on',false));ok(r&&r.on===false&&r.start===false,'ayardan kapatılıyor');
    const son=new Promise(r=>s.a.on('close',()=>r(true)));await kapat().catch(()=>{});ok(await Promise.race([son,sleep(10000).then(()=>false)]),'özellik kapalıyken pencere kapanınca uygulama tamamen kapanıyor');
    const q=await ac(H);await hazir(q.w);ok(await q.w.evaluate(()=>EEDesktop.bg.on===false&&!ARKA),'seçim yeniden açılışta korunuyor');await q.w.evaluate(()=>EEDesktop.bgSet('on',true));const c=new Promise(r=>q.a.on('close',()=>r(true)));await q.a.evaluate(({app})=>{app.quit()}).catch(()=>{});ok(await Promise.race([c,sleep(10000).then(()=>false)]),'“Çıkış” ve güncelleme arka planda takılmadan kapatıyor')}
  srv.close();finish('windows');
})().catch(e=>{console.log('FAIL beklenmeyen hata → '+e.message.slice(0,500));process.exit(1)});
