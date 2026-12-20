// Faz 2: çok günlü yayın akışı + büyük liste performansı (500 kanal × 2 gün). Çalıştırma: node tests/epggrid.js
const {ok,finish,startServer,browser,openApp,until}=require('./lib');
const N=500;let M='#EXTM3U\n';for(let i=1;i<=N;i++)M+=`#EXTINF:-1 tvg-id="ch${i}" group-title="G${i%20}",Kanal ${i}\nU/fx/hls/ok.m3u8?c=${i}\n`;
(async()=>{
  const srv=await startServer((u,q,r)=>{if(u=='/big.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(M.replace(/U\//g,srv.url));return true}return false});
  const b=await browser();
  try{
    const {p,errs}=await openApp(b,srv.url);
    // parseEpg 3 günü tutar, daha ötesini ve bitmişleri atar
    const pe=await p.evaluate(()=>{const f=d=>{const x=new Date(Date.now()+d);const z=n=>String(n).padStart(2,'0');return`${x.getUTCFullYear()}${z(x.getUTCMonth()+1)}${z(x.getUTCDate())}${z(x.getUTCHours())}${z(x.getUTCMinutes())}00 +0000`};
      const P=(a,bb,t)=>`<programme start="${f(a)}" stop="${f(bb)}" channel="x"><title>${t}</title></programme>`,H=36e5;
      const o=parseEpg('<tv>'+P(-3*H,-2*H,'bitti')+P(-H,H,'şimdi')+P(40*H,41*H,'yarın sonrası')+P(80*H,81*H,'4. gün')+'</tv>');return(o.x||[]).map(x=>x.t)});
    ok(JSON.stringify(pe)==JSON.stringify(['şimdi','yarın sonrası']),'EPG: bitenler atılır, 3 güne kadar tutulur',JSON.stringify(pe));
    await p.evaluate(u=>ingest({url:u},'Büyük liste',{url:u}),srv.url+'big.m3u');
    if(!await until(p,()=>S.lists.length==1&&IX&&IX.live.all.length==500,null,30000))throw new Error('liste eklenemedi');
    // 500 kanal × 2 gün sahte program verisi (30 dk'lık programlar = 96 program/kanal, toplam 48.000)
    const tot=await p.evaluate(n=>{const d=new Date();d.setHours(0,0,0,0);const t0=+d,E={};let c=0;for(let i=1;i<=n;i++){const a=[];for(let j=0;j<96;j++){const s=t0+j*18e5;a.push({s,e:s+18e5,t:'Program '+i+'-'+j});c++}E['ch'+i]=a}epg=E;paint();return c},N);
    await p.evaluate(()=>goPage('live'));await p.waitForTimeout(500);
    ok(await p.evaluate(()=>$('#lGd').style.display!='none'),'Canlı TV sayfasında "Yayın akışı" düğmesi görünür (EPG varken)');
    const t1=await p.evaluate(()=>{const a=performance.now();openGuide();return performance.now()-a});
    const st=await p.evaluate(()=>({rows:$('#gdB').querySelectorAll('.gr').length,btn:$('#gdB').querySelectorAll('button').length,days:$('#gdD').children.length,now:!!$('#gdB .gnow'),nowP:$('#gdB .gp.now')!=null}));
    ok(st.rows>0&&st.rows<40,'yalnızca görünen satırlar çiziliyor (500 kanaldan '+st.rows+')',JSON.stringify(st));
    ok(st.days==2&&st.now&&st.nowP,'gün seçimi (2 gün), şimdi çizgisi ve yayındaki program işaretli',JSON.stringify(st));
    ok(t1<400,`ızgara açılışı hızlı (${t1.toFixed(0)} ms, sınır 400 ms)`);
    // Kaydırma: en alta in, satır sayısı yine sınırlı kalmalı
    const sc=await p.evaluate(async()=>{const S2=$('#gdS'),ts=[];for(let k=1;k<=10;k++){S2.scrollTop=S2.scrollHeight*k/10;const a=performance.now();gdDraw();ts.push(performance.now()-a);await new Promise(r=>requestAnimationFrame(r))}
      return{max:Math.max(...ts),rows:$('#gdB').querySelectorAll('.gr').length,last:!!$('#gdB .gr .gc[data-gi="499"]')}});
    ok(sc.rows<40&&sc.last,'kaydırınca son kanala ulaşılıyor, DOM büyümüyor',JSON.stringify(sc));
    ok(sc.max<150,`ekran ekran atlayarak kaydırma (en kötü ${sc.max.toFixed(1)} ms, sınır 150 ms)`);
    await p.evaluate(()=>$('#gdD [data-gd="1"]').click());await p.waitForTimeout(200);
    {const y=await p.evaluate(()=>({on:$('#gdD [data-gd="1"]').classList.contains('on'),now:!!$('#gdB .gnow'),gp:document.querySelectorAll('#gdB .gp').length,gr:document.querySelectorAll('#gdB .gr').length,sl:$('#gdS').scrollLeft,st:$('#gdS').scrollTop}));ok(y.on&&!y.now&&y.gp>0,'"Yarın" sekmesi programları gösteriyor',JSON.stringify(y))}
    // Yayındaki programa tıklayınca kanal açılır
    await p.evaluate(()=>$('#gdD [data-gd="0"]').click());await p.waitForTimeout(200);
    await p.evaluate(()=>$('#gdB .gp.now').click());await p.waitForTimeout(800);
    ok(await p.evaluate(()=>!$('#gd').open&&cur&&cur.k=='live'),'yayındaki programa basınca kanal açılıyor');
    console.log(`  bilgi: ${tot} program, açılış ${t1.toFixed(0)} ms`);
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'EPG ızgara testi',e.message)}
  await b.close();srv.close();finish('epggrid');
})();
