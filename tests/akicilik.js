// Akıcılık ve kumanda kaydırması. Çalıştırma: node tests/akicilik.js
const fs=require('fs'),path=require('path'),{execFileSync}=require('child_process');
const {ROOT,FIX,ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
(async()=>{
  const srv=await startServer(),b=await browser(),u=srv.url;
  // Geçmeli (1080i benzeri) kısa örnek
  if(!fs.existsSync(path.join(FIX,'gec.ts')))execFileSync('ffmpeg',['-y','-loglevel','error','-f','lavfi','-i','testsrc2=size=320x240:rate=50','-f','lavfi','-i','sine=frequency=440','-t','8','-vf','tinterlace=interleave_top,setfield=tff','-c:v','libx264','-flags','+ilme+ildct','-x264-params','tff=1','-pix_fmt','yuv420p','-g','25','-c:a','aac','-f','mpegts',path.join(FIX,'gec.ts')],{stdio:'inherit'});
  const guclu=()=>{Object.defineProperty(navigator,'deviceMemory',{get:()=>8});Object.defineProperty(navigator,'hardwareConcurrency',{get:()=>8})},tv=()=>{window.AndroidBridge={isTv:()=>true}};
  const cal=(p,x)=>p.evaluate(x=>{document.querySelectorAll('dialog[open]').forEach(d=>d.close());play({k:'live',g:'Ulusal',n:'K',key:'k'+x,u:x})},x);
  try{
    for(const [ad,init] of [['masaüstü',guclu],['TV',tv]]){
      const {c,p,errs}=await openApp(b,u,{init});await until(p,()=>!document.querySelector('#intro'));
      await cal(p,u+'fx/hls/ok.m3u8');await until(p,()=>slots[0].v.currentTime>.5);await p.evaluate(()=>M.classList.add('idle'));await sleep(600);
      const an=await p.evaluate(()=>[...document.querySelectorAll('*')].flatMap(e=>['','::before','::after'].map(x=>[e,x,getComputedStyle(e,x||null)])).filter(([e,x,s])=>e.getClientRects().length&&(!x||!/^(none|normal)$/.test(s.content))&&s.animationName!='none'&&/infinite/.test(s.animationIterationCount)&&s.animationPlayState!='paused').map(([e,x,s])=>(e.id||e.className)+x+' '+s.animationName));
      ok(!an.length,ad+': oynatırken arkada animasyon çalışmıyor',an.join());
      ok(await p.evaluate(()=>getComputedStyle(M).willChange=='auto'&&getComputedStyle(M).transform=='none'),ad+': video kalıcı efekt katmanında değil');
      ok(await p.evaluate(()=>slots[0].hls.config.maxLiveSyncPlaybackRate==1),ad+': HLS canlı yayın hızlandırılmıyor');
      // kısa bekleme ekranı karartmaz, uzun beklemede saydam simge çıkar
      const w=()=>p.evaluate(()=>({g:getComputedStyle(slots[0].wd).display!='none',z:getComputedStyle(slots[0].wd).backgroundImage}));
      await p.evaluate(()=>{const v=slots[0].v;Object.defineProperty(v,'readyState',{get:()=>2,configurable:true});v.dispatchEvent(new Event('waiting'))});await sleep(250);const k=await w();await sleep(1000);const z=await w();
      ok(!k.g,ad+': kısa takılmada görüntü kararmıyor');ok(z.g&&z.z=='none',ad+': uzun takılmada simge saydam zeminde',JSON.stringify(z));
      await p.evaluate(()=>{delete slots[0].v.readyState;slots[0].v.dispatchEvent(new Event('playing'))});ok(!(await w()).g,ad+': yayın sürünce simge kalkıyor');
      ok(await p.evaluate(()=>SCAN.il===false&&!DI.s),ad+': aşamalı yayında düzeltme devreye girmiyor');
      await cal(p,u+'fx/gec.ts');await until(p,()=>slots[0].v.currentTime>.3&&slots[0].ts);
      ok(await p.evaluate(()=>slots[0].ts._config?slots[0].ts._config.liveSync===false:true),ad+': TS canlı yayın hızlandırılmıyor');
      const g=await p.evaluate(()=>({il:SCAN.il,di:!!DI.s,off:DI.off}));const rv=await p.evaluate(()=>'requestVideoFrameCallback' in HTMLVideoElement.prototype);ok(g.il===true&&(ad=='TV'||!rv?!g.di:g.di||g.off),ad+': geçmeli yayın tanınıyor'+(ad=='TV'?' (hafif modda düzeltme kapalı)':', düzeltme açık'),JSON.stringify(g));
      await p.evaluate(()=>stopAll());ok(await p.evaluate(()=>!document.querySelector('canvas.di')&&!DI.s),ad+': kapanınca düzeltme temizleniyor');
      ok(!errs.length,ad+': sayfa hatası yok',errs.join('|'));await c.close();
    }
    // Kumanda: çok kategorili listede seçilen öğe hep görünür
    let m='#EXTM3U\n';for(let i=0;i<120;i++)m+=`#EXTINF:-1 group-title="Grup ${i%40}",Kanal ${i}\n${u}fx/hls/ok.m3u8?k=${i}\n#EXTINF:-1 group-title="Filmler ${i%40}",Film ${i} (2020)\n${u}fx/vod.mp4?f=${i}\n#EXTINF:-1 group-title="Diziler ${i%40}",Dizi ${i} S01E01\n${u}fx/vod.mp4?d=${i}\n`;
    const {c,p,errs}=await openApp(b,u,{init:tv,viewport:{width:960,height:540}});await until(p,()=>!document.querySelector('#intro'));await p.evaluate(m=>ingest({text:m},'D'),m);
    const gor=()=>p.evaluate(()=>{const e=document.activeElement,r=e.getBoundingClientRect();let t=0,l=0,b=innerHeight,s=innerWidth,x=e.parentElement;for(;x&&x!=document.body;x=x.parentElement){const o=getComputedStyle(x);if(/auto|scroll|hidden/.test(o.overflowX+o.overflowY)){const q=x.getBoundingClientRect();t=Math.max(t,q.top);b=Math.min(b,q.bottom);l=Math.max(l,q.left);s=Math.min(s,q.right)}}return e!=document.body&&r.top>=t-3&&r.bottom<=b+3&&r.left>=l-3&&r.right<=s+3});
    for(const [ad,pg,sec,tus,geri] of [['Canlı TV kategorileri','live','#lCat .chip','ArrowDown','ArrowUp'],['film kategorileri','movie','#v-movie .chips:not(.ct) .chip','ArrowRight','ArrowLeft'],['dizi kategorileri','series','#v-series .chips:not(.ct) .chip','ArrowRight','ArrowLeft'],['film satırları','movie','#v-movie .cd','ArrowDown','ArrowUp']]){
      await p.evaluate(x=>goPage(x),pg);await sleep(500);await p.evaluate(x=>document.querySelector(x).focus(),sec);let kotu=0;
      for(const [t,n] of [[tus,22],[geri,12]])for(let i=0;i<n;i++){await p.keyboard.press(t);await sleep(40);if(i%4==3){await sleep(pg=='live'||t=='ArrowRight'||t=='ArrowLeft'?60:650);if(!await gor())kotu++}}
      if(ad=='film satırları'){await p.evaluate(()=>{$('#v-movie').scrollTop=0;document.querySelector('#v-movie .cd').focus()});await sleep(300);for(let i=0;i<20;i++){await p.keyboard.press('ArrowDown');await sleep(60)}
        const n=await p.evaluate(()=>[...document.querySelectorAll('#v-movie .rw')].indexOf(document.activeElement.closest('.rw')));ok(n>=19,'TV: aşağı tuşu her basışta bir satır iniyor, yüklenmemiş satırda kilitlenmiyor',n+'. satırda kaldı')}
      ok(!kotu,'TV: '+ad+' kumandayla gezerken seçim hep ekranda',kotu+' kez dışarıda')}
    // Zayıf ekran kartı: kaydırma satırları tek katman, izlerken videonun üstünde görünmeyen katman yok
    ok(await p.evaluate(()=>['.rs','.chips'].every(s=>{const e=document.querySelector('#v-movie '+s),c=getComputedStyle(e);return c.position=='relative'&&c.zIndex=='0'})),'afiş satırları kendi içinde tek katman');
    await p.evaluate(u=>play({k:'live',g:'Grup 1',n:'Kanal X',key:'kx',u}),srv.url+'fx/raw.ts');await until(p,()=>A().v.currentTime>.3);
    await p.evaluate(()=>{wake()});await sleep(450);ok(await p.evaluate(()=>getComputedStyle($('#info')).visibility=='visible'&&getComputedStyle($('#info')).opacity=='1'),'kumandaya basınca yayın başlığı görünüyor');
    await p.evaluate(()=>{clearTimeout(idleT);M.classList.add('idle')});await sleep(700);const ust=await p.evaluate(()=>['#info','#cpl','#chP'].filter(s=>{const c=getComputedStyle($(s));return c.display!='none'&&c.visibility!='hidden'}));ok(!ust.length,'izlerken videonun üstünde gizli katman kalmıyor',ust.join());
    await p.evaluate(()=>chShow());await sleep(400);ok(await p.evaluate(()=>getComputedStyle($('#chP')).visibility=='visible'&&$('#chP').contains(document.activeElement)),'kanal listesi açılıyor ve odak içinde');
    await p.evaluate(()=>chClose());await sleep(450);ok(await p.evaluate(()=>getComputedStyle($('#chP')).display=='none'),'kapanan kanal listesi çizilmiyor');await p.evaluate(()=>stopAll());
    ok(!errs.length,'TV gezinme: sayfa hatası yok',errs.join('|'));await c.close();
    const sh=fs.readFileSync(path.join(ROOT,'proje.sh'),'utf8');ok(/<activity-alias[^>]*TvHome[^>]*tv_banner/.test(sh)&&(sh.match(/LEANBACK_LAUNCHER/g)||[]).length==1,'Android TV girişi ayrı bileşen ve yeni afişle');
    ok(!/appendSwitch\('(ignore-gpu-blocklist|enable-zero-copy)'/.test(sh),'Windows: ekran kartı kara listesi ve zero-copy zorlaması yok');
  }catch(e){ok(false,'beklenmeyen hata',e.stack)}
  await b.close();srv.close();finish('akicilik');
})();
