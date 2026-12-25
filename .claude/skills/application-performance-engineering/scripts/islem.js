// açılış + arayüz işlemleri; argüman: CPU yavaşlatma katsayısı
const {ac,oz,until,sleep}=require('./ortak');
(async()=>{const T=+process.argv[2]||1,N=+process.argv[3]||7;const a=await ac(process.env.HTML||'index.html'),{p,c,srv}=a;const cdp=await c.newCDPSession(p);
await p.evaluate(async s=>{const c={s,u:'hesap1',p:'x'};await ingest({xt:c},'h1',{xt:c});saveNow()},srv.url.replace(/\/$/,''));
await cdp.send('Emulation.setCPUThrottlingRate',{rate:T});
await p.addInitScript(()=>{window._lt=[];try{new PerformanceObserver(l=>l.getEntries().forEach(e=>_lt.push([Math.round(e.startTime),Math.round(e.duration)]))).observe({entryTypes:['longtask']})}catch(e){}});
const R={},ek=(k,v)=>(R[k]=R[k]||[]).push(v);
for(let i=0;i<N;i++){await a.go();await until(p,()=>itemsReady&&IX&&document.querySelector('#v-home .cd'),null,60000);
 const b=await p.evaluate(()=>({ready:PERF.ready,lt:_lt.filter(x=>x[0]<=PERF.ready+4000)}));ek('açılış: veri hazır',b.ready);ek('açılış: en uzun kilit',Math.max(0,...b.lt.map(x=>x[1])));ek('açılış: toplam uzun görev',b.lt.reduce((x,y)=>x+y[1],0));
 await sleep(1500);
 const o=await p.evaluate(async()=>{const o={},m=(k,f)=>{const t=performance.now();f();o[k]=performance.now()-t};
  const t=performance.now();const d=await idb('get',S.lists[0].id);o['idb okuma']=performance.now()-t;
  m('grpSeries',()=>grpSeries(d,S.lists[0].id,new Map()));m('buildIndex',()=>{IX=buildIndex()});m('saveNow',()=>saveNow());
  m('ana sayfa çizimi',()=>renderPage('home',true));m('film sayfası çizimi',()=>{goPage('movie');renderPage('movie',true);document.body.offsetHeight});m('canlı sayfası çizimi',()=>{goPage('live');renderPage('live',true);document.body.offsetHeight});
  ITEMS.forEach(x=>{x._f=undefined});goPage('search');const q=s=>{$('#q').value=s;doSearch();document.body.offsetHeight};m('arama soğuk (ilk)',()=>q('kara'));m('arama "a" (çok sonuç)',()=>q('a'));m('arama "kara gece"',()=>q('kara gece'));
  const s=performance.now();openGrid('t',IX.movie.all);document.body.offsetHeight;o['30 bin film ızgarası aç']=performance.now()-s;
  const g=$('#gGrid');let mx=0,tt=0;for(let i=1;i<=40;i++){g.scrollTop=i*250;const z=performance.now();vgPaint(g);g.offsetHeight;const y=performance.now()-z;mx=Math.max(mx,y);tt+=y}o['ızgara adımı ort.']=tt/40;o['ızgara adımı en kötü']=mx;
  $('#gSort').value='az';m('A-Z sıralama 30 bin',()=>gridShow());o._dom=document.querySelectorAll('*').length;o._S=JSON.stringify(S).length;return o});
 for(const k in o)ek(k,o[k])}
console.log(`== CPU ${T}x, n=${N}, ortanca [en az–en çok] ms`);for(const k in R)console.log(k.padEnd(28),oz(R[k]));console.log('hata:',a.errs.join('|')||'yok');await a.kap();process.exit()})().catch(e=>{console.log('HATA',e.message);process.exit(1)})
