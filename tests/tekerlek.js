// Bilgisayarda: canlı yayın izlerken sol kanal listesi açıkken fare tekerleği sesi değil listeyi kaydırır.
// Liste kapalıyken tekerlek yine sesi değiştirir.
const {ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
(async()=>{const srv=await startServer();const b=await browser();
const {c,p,errs}=await openApp(b,srv.url,{viewport:{width:1280,height:720}});
await until(p,()=>typeof addUrl=='function'&&!document.querySelector('#intro'));
await p.evaluate(u=>{let m='#EXTM3U\n';for(let i=0;i<60;i++)m+=`#EXTINF:-1 group-title="Haber",Kanal ${i}\n${u}fx/raw.ts?k=${i}\n`;return ingest({text:m},'L',{url:'http://x.test/a'});},srv.url);
await until(p,()=>itemsReady&&IX&&IX.live.all.length>=60);
await p.evaluate(()=>play(IX.live.all[0]));await until(p,()=>A()&&A().v&&A().v.currentTime>.2,null,10000);
await p.evaluate(()=>{setVol(.6,1);rows=IX.live.all.filter(x=>x.k=='live');chShow()});await sleep(400);
ok(await p.evaluate(()=>$('#chP').classList.contains('on')&&$('#chL').children.length>=40),'kanal listesi açık ve dolu',await p.evaluate(()=>$('#chL').children.length));
ok(await p.evaluate(()=>$('#chL').scrollHeight>$('#chL').clientHeight+100),'liste kaydırılabilir yükseklikte');
// Fare listenin üzerinde: tekerlek listeyi kaydırmalı, ses değişmemeli
const v0=await p.evaluate(()=>slots[0].v.volume);
await p.mouse.move(200,400);await p.mouse.wheel(0,600);await sleep(250);
const r1=await p.evaluate(()=>({st:$('#chL').scrollTop,v:slots[0].v.volume}));
ok(r1.st>40,'liste üzerinde tekerlek listeyi aşağı kaydırıyor','scrollTop='+r1.st);
ok(Math.abs(r1.v-v0)<1e-6,'liste üzerinde tekerlek sesi değiştirmiyor','ses '+v0+'→'+r1.v);
await p.mouse.wheel(0,-600);await sleep(250);
ok(await p.evaluate(()=>$('#chL').scrollTop)<r1.st,'tekerlek yukarı da kaydırıyor');
// Fare video alanında (liste dışında): tekerlek sesi değiştirmeli
await p.mouse.move(950,360);await p.mouse.wheel(0,200);await sleep(200);
const v2=await p.evaluate(()=>slots[0].v.volume);
ok(v2<v0-0.01,'liste açıkken bile video üzerinde tekerlek sesi kısıyor','ses '+v0+'→'+v2);
// Liste kapalıyken tekerlek yine sesi değiştirir
await p.evaluate(()=>{chClose();setVol(.6,1)});await sleep(300);
await p.mouse.move(400,360);await p.mouse.wheel(0,-200);await sleep(200);
ok(await p.evaluate(()=>slots[0].v.volume)>0.6,'liste kapalıyken tekerlek sesi açıyor');
await p.evaluate(()=>stopAll());
ok(!errs.length,'konsol hatası yok',errs.join(' | '));
await b.close();srv.close();finish('tekerlek')})().catch(e=>{console.log('HATA',e.stack||e);process.exit(1)});
