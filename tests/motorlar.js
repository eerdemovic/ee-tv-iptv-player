// Aynı temel senaryoyu birden çok eski motorda çalıştırır. Çalıştırma: node tests/motorlar.js <klasör>… (klasörler: tests/eski-motor.js)
const fs=require('fs'),path=require('path'),zlib=require('zlib');const {ROOT,FIX,ok,finish,startServer,sleep}=require('./lib');
const src=fs.readFileSync(path.join(ROOT,'index.html'),'utf8');
(async()=>{
  // Yazım denetimi: Chrome 80 öncesi motorlar "??" ve "?." görünce kodun tamamını reddeder
  const js=src.replace(/<script>window\.I18N=[\s\S]*?<\/script>/,'')+fs.readFileSync(path.join(ROOT,'watchparty.js'),'utf8');const y=js.match(/[\w)\]]\?\?[\w('"\[]|[\w)\]]\?\.[A-Za-z_(\[]/);ok(!y,'kaynakta ?? ve ?. yazımı yok',y&&y[0]);
  // Kendi sıkıştırma açıcımız: saklı, sabit ve değişken bloklar
  {const a=src.indexOf('function inflate(d,p,size)'),b=src.indexOf('\n',src.indexOf('function gunzip(d)')),{inflate,gunzip}=new Function(src.slice(a,b)+';return{inflate,gunzip}')();let k=0;
    for(const s of [Buffer.from('a'),Buffer.from('Şimdi '.repeat(5000)),require('crypto').randomBytes(90000),Buffer.from(src.slice(0,400000))])for(const o of [{level:0},{level:9},{strategy:zlib.constants.Z_FIXED}])if(Buffer.compare(Buffer.from(inflate(new Uint8Array(zlib.deflateRawSync(s,o)),0)),s)||Buffer.compare(Buffer.from(gunzip(new Uint8Array(zlib.gzipSync(s,o)))),s))k++;ok(!k,'gzip ve zip içerikleri birebir açılıyor',k+' hata')}
  const srv=await startServer();
  if(!fs.existsSync(path.join(FIX,'r50.ts')))require('child_process').execFileSync('ffmpeg',['-y','-loglevel','error','-f','lavfi','-i','testsrc2=size=320x180:rate=50','-f','lavfi','-i','sine=frequency=440','-t','12','-c:v','libx264','-preset','ultrafast','-pix_fmt','yuv420p','-g','50','-c:a','aac','-f','mpegts',path.join(FIX,'r50.ts')]);
  await Promise.all(process.argv.slice(2).map(async x=>{const d=path.resolve(x);let b,ad=path.basename(d);try{
    b=await require(path.join(d,'node_modules/puppeteer-core')).launch({executablePath:path.join(d,'chromium'),headless:true,args:['--no-sandbox','--disable-dev-shm-usage','--autoplay-policy=no-user-gesture-required','--no-proxy-server','--lang=tr-TR'],env:{...process.env,LD_LIBRARY_PATH:d+'/lib:'+d}});
    const p=await b.newPage(),errs=[];await p.setViewport({width:1280,height:720});p.on('pageerror',e=>errs.push(e.message.split('\n')[0]));
    await p.evaluateOnNewDocument(()=>{const st={r:60,m:[{id:1,r:60},{id:2,r:50}],alt:[],pref:-1};window._dm=[];window.AndroidBridge={isTv:()=>true,dispInfo:()=>JSON.stringify(st),dispMode:i=>{window._dm.push(i);st.r=i==2?50:60}}});
    const bek=async(f,ms)=>{const t0=Date.now();while(Date.now()-t0<ms){if(await p.evaluate(f).catch(()=>false))return true;await sleep(200)}return false};
    await p.goto(srv.url);ad='Chrome '+await p.evaluate(()=>/Chrome\/(\d+)/.exec(navigator.userAgent)[1]);
    const ac=await bek(()=>typeof play=='function'&&!document.querySelector('#intro'),15000);ok(ac,ad+': uygulama açılıyor',errs.join('|'));if(!ac)return;
    await p.evaluate(async u=>{let m='#EXTM3U\n';for(let i=0;i<30;i++)m+=`#EXTINF:-1 group-title="Grup ${i%4}",Kanal ${i}\n${u}fx/r50.ts?k=${i}\n#EXTINF:-1 group-title="Filmler ${i%4}",Film ${i} (2020)\n${u}fx/vod.mp4?f=${i}\n`;document.querySelectorAll('dialog[open]').forEach(d=>d.close());S.hz='on';await ingest({text:m},'D');goPage('movie')},srv.url);
    await bek(()=>document.querySelector('#v-movie .cd .ps'),8000);await sleep(400);const a=await p.evaluate(()=>{const r=document.querySelector('#v-movie .cd .ps').getBoundingClientRect();return r.height/r.width});ok(Math.abs(a-1.5)<.02,ad+': afişler tam boyda',a+'');
    await p.evaluate(()=>document.querySelector('#v-movie .cd').click());await sleep(700);const h=await p.evaluate(()=>{const r=document.querySelector('#det').getBoundingClientRect();return[r.top,innerHeight-r.bottom,r.width,r.height].map(Math.round)});ok(h[0]>=0&&h[1]>=-1&&h[2]<=940&&h[3]>300,ad+': detay sayfası ekranın içinde',h.join());
    await p.evaluate(()=>{document.querySelector('#det').close();openDlg('main');pushPg('other');pushPg('buf')});await sleep(250);await p.keyboard.press('Enter');await sleep(350);await p.keyboard.press('ArrowDown');await sleep(120);await p.keyboard.press('Enter');await sleep(150);ok(await p.evaluate(()=>S.perf=='high'),ad+': ayar listesi kumandayla çalışıyor');
    if(await p.evaluate(()=>MediaSource.isTypeSupported('video/mp4;codecs="avc1.64002a"'))){await p.evaluate(u=>{document.querySelectorAll('dialog[open]').forEach(d=>d.close());play({k:'live',g:'G',n:'K',key:'k1',u:u+'fx/r50.ts'})},srv.url);ok(await bek(()=>slots[0].v.currentTime>1&&RT.f==50&&_dm.join()=='2',12000),ad+': yayın oynuyor, 50 fps ölçülüp ekran hızı isteniyor')}
    else console.log('BILGI '+ad+': bu masaüstü derlemesinde H.264 yok, oynatma burada sınanamıyor');
    ok(!errs.length,ad+': sayfa hatası yok',errs.join('|'))}catch(e){ok(false,ad+': beklenmeyen hata',e.message)}finally{b&&await b.close()}}));
  srv.close();finish('motorlar');
})();
