// TV arayüzü testleri (odak göstergeleri, günün önerileri sayısı). Çalıştırma: node tests/tvui.js
const {ok,finish,startServer,browser,openApp,until}=require('./lib');
const SHOT=process.env.SHOT_DIR||'';
let M='#EXTM3U\n';
for(let i=1;i<=30;i++)M+=`#EXTINF:-1 group-title="Filmler",Film ${i} (20${10+i%15})\nU/movie/u/p/${i}.mp4\n`;
for(let i=1;i<=5;i++)M+=`#EXTINF:-1 tvg-id="c${i}" group-title="Ulusal",Kanal ${i}\nU/fx/hls/ok.m3u8\n`;
(async()=>{
  const srv=await startServer((u,q,r)=>{if(u=='/list.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(M.replace(/U\//g,srv.url));return true}return false});
  const b=await browser();
  try{
    const {p,errs}=await openApp(b,srv.url,{init:()=>{window.AndroidBridge={isTv:()=>true}}});
    ok(await p.evaluate(()=>TV&&document.body.classList.contains('tv')),'TV modu açık');
    await p.evaluate(u=>ingest({url:u},'TV liste',{url:u}),srv.url+'list.m3u');
    if(!await until(p,()=>S.lists.length==1&&IX&&IX.movie.all.length==30,null,20000))throw new Error('liste eklenemedi');
    await p.evaluate(()=>{dirty&&dirty();renderPage('home',true)});await p.waitForTimeout(800);
    const cnt=await p.evaluate(()=>[...document.querySelectorAll('.rw')].map(r=>[(r.querySelector('h2,h3,.rh')||{}).textContent||'',r.querySelectorAll('.cd:not(.all)').length]));
    const daily=cnt.filter(x=>/Günün/.test(x[0]));
    ok(daily.length>0&&daily.every(x=>x[1]<=3),'TV: "Günün …" satırları en fazla 3 içerik',JSON.stringify(cnt));
    // Kart odağı: yeşil dış çizgi yok, görselle bütünleşik gösterge var
    await p.evaluate(()=>document.querySelector('.rw .cd:not(.all)').focus());await p.waitForTimeout(400);
    const f=await p.evaluate(()=>{const c=document.activeElement,ps=c.querySelector('.ps'),a=getComputedStyle(ps,'::after');return{ol:getComputedStyle(c).outlineStyle,ps:getComputedStyle(ps).boxShadow,af:a.opacity,afs:a.boxShadow}});
    ok(f.ol=='none'&&!/rgb\(\s*\d+,\s*\d+,\s*\d+\)\s+0px\s+0px\s+0px\s+3px/.test(f.ps)&&f.af=='1'&&/inset/.test(f.afs),'TV: kart odağında dış halka yok, iç gösterge görünür',JSON.stringify(f));
    if(SHOT)await p.screenshot({path:SHOT+'/tv-kart-odak.png'});
    // Oynatıcı: tam ekranda odaklanan ikon görünür (beyaz zemin + koyu ikon)
    await p.evaluate(()=>{play(IX.live.all[0]);document.querySelector('#main').classList.add('fsm')});await p.waitForTimeout(900);
    const res=[];for(const s of ['#bPlay','#bBack']){await p.evaluate(s=>$(s).focus(),s);await p.waitForTimeout(350);res.push(await p.evaluate(s=>{const e=$(s),fo=document.activeElement==e,cs=getComputedStyle(e),sv=e.querySelector('svg.i');return[s+(fo?'':'(odaksız)'),cs.backgroundColor,sv?getComputedStyle(sv).fill:cs.color]},s))}
    ok(res.every(r=>r[1]=='rgb(255, 255, 255)'&&/rgb\(10, 12, 18\)/.test(r[2])),'TV tam ekran: odaklı oynatıcı ikonu beyaz zemin üstünde koyu (görünür)',JSON.stringify(res));
    if(SHOT){await p.evaluate(()=>$('#bPlay').focus());await p.waitForTimeout(300);await p.screenshot({path:SHOT+'/tv-oynatici-odak.png'})}
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'TV arayüz testi',e.message)}
  await b.close();srv.close();finish('tvui');
})();
