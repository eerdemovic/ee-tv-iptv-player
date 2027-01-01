// Program hatırlatıcı + yayın akışında arama. Çalıştırma: node tests/hatirlat.js
const {ok,finish,startServer,browser,openApp,until}=require('./lib');
const N=500;let M='#EXTM3U\n';for(let i=1;i<=N;i++)M+=`#EXTINF:-1 tvg-id="ch${i}" group-title="${i==3?'XXX Adult':'G'+i%20}",Kanal ${i}\nU/fx/hls/ok.m3u8?c=${i}\n`;
(async()=>{
  const srv=await startServer((u,q,r)=>{if(u=='/big.m3u'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(M.replace(/U\//g,srv.url));return true}return false}),b=await browser();
  try{
    const {p,errs}=await openApp(b,srv.url);
    await p.evaluate(u=>ingest({url:u},'Büyük liste',{url:u}),srv.url+'big.m3u');
    if(!await until(p,()=>S.lists.length==1&&IX&&IX.live.all.length==500,null,30000))throw new Error('liste eklenemedi');
    await p.evaluate(n=>{const t0=Math.floor(Date.now()/18e5)*18e5,E={};for(let i=1;i<=n;i++)E['ch'+i]=Array.from({length:96},(_,j)=>({s:t0+(j-1)*18e5,e:t0+j*18e5,t:'Program '+i+'-'+j}));
      E.ch7[1].t='Gece Haberleri';E.ch5[3].t='Şampiyonluk Yolu';E.ch9[1].t='<b>Şampiyonluk</b> özel';E.ch3[3].t='Şampiyonluk gizli';E.ch8[90].t='Şampiyonluk çok sonra';epg=E;paint();goPage('search')},N);
    await until(p,()=>!$('#intro'),null,15000);
    const ara=q=>p.evaluate(q=>{$('#q').value=q;const a=performance.now();doSearch();return performance.now()-a},q);
    await ara('sampiyonluk');await until(p,()=>$('#qP .pr'));
    let r=await p.evaluate(()=>({t:[...document.querySelectorAll('#qP .pr b')].map(x=>x.textContent),e:[...document.querySelectorAll('#qP .pr em')].map(x=>x.textContent),bos:!!$('#qR .empty')}));
    ok(JSON.stringify(r.t)==JSON.stringify(['<b>Şampiyonluk</b> özel','Şampiyonluk Yolu']),'aramada program çıkıyor: Türkçe harfsiz yazım, saat sırası, HTML kaçışı; kilitli grup ve 24 saat sonrası yok',JSON.stringify(r));
    ok(r.e[0]=='Şu an yayında'&&r.e[1]=='Hatırlat'&&!r.bos,'yayındaki ve gelecek program ayrı gösteriliyor',JSON.stringify(r));
    r=await p.evaluate(()=>{TV=true;document.body.classList.add('tv');const a=document.querySelector('#qP .pr');a.focus();return document.activeElement===a});await p.keyboard.press('ArrowDown');const k1=await p.evaluate(()=>document.activeElement.dataset.pr);await p.keyboard.press('ArrowUp');await p.keyboard.press('ArrowUp');const k2=await p.evaluate(()=>{const e=document.activeElement;TV=false;document.body.classList.remove('tv');return e!==document.body&&!e.dataset.pr});
    ok(r&&k1=='1'&&k2,'kumandayla program satırlarına inilip çıkılıyor',JSON.stringify([r,k1,k2]));
    await p.evaluate(()=>$('#qP [data-pr="1"]').click());
    r=await p.evaluate(()=>({n:S.rem.length,k:S.rem[0].k==IX.live.all.find(c=>c.id=='ch5').key,e:$('#qP [data-pr="1"] em').textContent}));
    ok(r.n==1&&r.k&&r.e=='Hatırlatıcı kurulu','gelecek programa basınca hatırlatıcı kuruluyor',JSON.stringify(r));
    // rehber
    r=await p.evaluate(()=>{openGuide();const b=$('#gdB [data-gi="4"][data-gj="3"]');if(!b)return{gece:1};b.dispatchEvent(new FocusEvent('focusin',{bubbles:true}));const o={rem:b.classList.contains('rem'),i:$('#gdI').textContent};b.click();o.sil=S.rem.length;o.c=b.classList.contains('rem');b.click();o.kur=S.rem.length;$('#gd').close();return o});
    ok(r.gece||(r.rem&&/Şampiyonluk Yolu.*Kanal 5.*Hatırlatıcı kurulu/.test(r.i)&&r.sil==0&&!r.c&&r.kur==1),r.gece?'rehber: program yarına düşüyor, bu saatte denenemedi':'rehberde işaretli, bilgi satırı dolu, ikinci basışta kalkıyor',JSON.stringify(r));
    // zamanı gelmeden / pencere açıkken / zamanı gelince
    r=await p.evaluate(()=>{remTick();const a=$('#rmD').open;S.rem[0].s=Date.now()+3e4;S.rem[0].e=Date.now()+18e5;$('#whats').showModal();remTick();const c=$('#rmD').open;$('#whats').close();remTick();return{a,c,d:$('#rmD').open,t:$('#rmT').textContent,n:S.rem.length,f:document.activeElement.id}});
    ok(!r.a&&!r.c&&r.d&&r.t=='Şampiyonluk Yolu'&&r.n==0&&r.f=='rmX','vakti gelince bir kez haber veriyor, başka pencerenin üstüne çıkmıyor, yanlış basışta kanal değişmiyor',JSON.stringify(r));
    await p.evaluate(()=>$('#rmG').click());ok(await until(p,()=>full&&cur&&cur.id=='ch5'&&!$('#rmD').open),'“Kanala geç” kanalı açıyor');
    r=await p.evaluate(()=>{S.rem=[{k:cur.key,s:Date.now()-9e6,e:Date.now()-8e6,t:'eski'}];remTick();return{o:$('#rmD').open,n:S.rem.length}});ok(!r.o&&r.n==0,'süresi geçmiş hatırlatıcı sessizce siliniyor');
    await p.evaluate(()=>{setFull(false);goPage('search')});
    const t=await ara('program 499');await until(p,()=>$('#qP .pr'));const uz=await p.evaluate(async()=>{let m=0,l=performance.now(),d=0;$('#q').value='olmayan kelime';doSearch();l=performance.now();while(d++<25){await new Promise(r=>setTimeout(r,0));const n=performance.now();m=Math.max(m,n-l);l=n}return m});
    console.log(`  bilgi: 48.000 programda arama; ilk sonuçlar ${t.toFixed(0)} ms, en uzun bekletme ${uz.toFixed(0)} ms`);ok(uz<60,'48.000 programda arama arayüzü dondurmuyor (sınır 60 ms)',uz);
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'hatırlatıcı testi',e.message)}
  await b.close();srv.close();finish('hatirlat');
})();
