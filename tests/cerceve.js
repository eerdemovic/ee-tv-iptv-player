// Televizyonda odak çerçevesi: köşesi yuvarlak öğede kare çizgi olmamalı (Chrome 94 öncesi outline kare çizer), halka kırpılmamalı.
const {ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
(async()=>{const srv=await startServer(),b=await browser();const {p,errs}=await openApp(b,srv.url,{init:"window.AndroidBridge={isTv:()=>true,nvOk:()=>false,pairStart:()=>'',pairStop(){},pairReply(){}}"});
await until(p,()=>!document.querySelector('#intro'));
await p.evaluate(async u=>{const s=document.createElement('style');s.textContent='*{transition:none!important;animation:none!important}';document.head.append(s);
let m='#EXTM3U\n';for(let i=0;i<30;i++)m+=`#EXTINF:-1 tvg-id="k${i}" group-title="Haber ${i%6}",Kanal ${i}\n${u}fx/hls/ok.m3u8?k=${i}\n#EXTINF:-1 group-title="Film ${i%6}",Film ${i} (20${10+i%9})\n${u}fx/vod.mp4?movie/${i}.mp4\n`;await ingest({text:m},'Ev listesi',{url:'http://x.test/a'});const n=Date.now();for(let i=0;i<30;i++)epg['k'+i]=[{s:n-1e6,e:n+1e6,t:'Haberler'}];gdBtn()},srv.url);
let kare=[],kirp=[],yok=[],top=0;
const tara=async(yer,kok)=>{await sleep(350);const r=await p.evaluate(kok=>{const o={kare:[],kirp:[],yok:[],n:0};const R=document.querySelector(kok);if(!R)return o;
 for(const e of R.querySelectorAll('button,input,select,textarea,a[href]')){if(!e.offsetWidth||e.disabled)continue;e.blur();const c0=getComputedStyle(e),on=[c0.backgroundColor,c0.borderColor,c0.boxShadow,c0.transform].join();e.focus();if(document.activeElement!==e)continue;o.n++;e.scrollIntoView({block:'nearest',inline:'nearest'});
  const c=getComputedStyle(e),ad=e.id?'#'+e.id:(e.className||e.tagName)+':'+e.textContent.trim().slice(0,14);
  if(c.outlineStyle!='none'&&parseFloat(c.outlineWidth)>0)o.kare.push(ad);
  const kutu=e.closest('.sbx'),ps=e.querySelector('.ps');if(!kutu&&!ps&&on==[c.backgroundColor,c.borderColor,c.boxShadow,c.transform].join())o.yok.push(ad);
  if(/0px 0px 0px [35]px/.test(c.boxShadow)&&!e.matches('.mi')){const P=/inset/.test(c.boxShadow)?-1:4,k=e.getBoundingClientRect();for(let x=e.parentElement;x&&x!=document.body;x=x.parentElement){const s=getComputedStyle(x);if(s.overflowX=='visible'&&s.overflowY=='visible')continue;const q=x.getBoundingClientRect();if(k.left-P<q.left||k.top-P<q.top||k.right+P>q.right||k.bottom+P>q.bottom){o.kirp.push(ad+' ⊂ '+(x.id||x.className));break}if(getComputedStyle(x).position=='fixed')break}}}return o},kok);
 top+=r.n;const f=a=>a.map(x=>yer+' '+x);kare.push(...f(r.kare));kirp.push(...f(r.kirp));yok.push(...f(r.yok))};
for(const g of ['home','live','movie','search']){await p.evaluate(g=>goPage(g),g);await tara(g,'#v-'+g)}await tara('üst','#top');
await p.evaluate(()=>openGrid('t',IX.movie.all));await tara('ızgara','#v-grid');
await p.evaluate(()=>openDlg('main'));await tara('ayarlar','#dlg');for(const g of await p.evaluate(()=>[...document.querySelectorAll('#dlg .pg')].map(x=>x.id.slice(3)))){if(g=='main'||g=='tel')continue;await p.evaluate(g=>pushPg(g),g);await tara(g,'#dlg')}await p.evaluate(()=>$('#dlg').close());
await p.evaluate(()=>{goPage('live');$('#lGd').click()});await tara('yayın akışı','#gd');await p.evaluate(()=>$('#gd').close());
await p.evaluate(()=>{goPage('movie');const e=document.querySelector('#v-movie .cd[data-k]');e.focus();e.click()});await sleep(700);const det=await p.evaluate(()=>$('#det').open);if(det){await tara('detay','#det');await p.evaluate(()=>$('#det').close())}
ok(det,'detay sayfası da tarandı');
await p.evaluate(()=>{rows=IX.live.all;play(rows[0]);goFull&&goFull()}).catch(()=>{});await until(p,()=>full,null,6000);await p.evaluate(()=>{wake&&wake()}).catch(()=>{});await tara('oynatıcı','#ctl');
console.log('  taranan öğe:',top);ok(top>120,'yeterince öğe tarandı',String(top));
ok(!kare.length,'kare çizilen odak çerçevesi yok',kare.length+': '+kare.slice(0,12).join(' | '));ok(!kirp.length,'odak halkası hiçbir yerde kırpılmıyor',kirp.length+': '+kirp.slice(0,25).join(' | '));ok(!yok.length,'odaklanan her öğe gözle ayırt ediliyor',yok.length+': '+yok.slice(0,20).join(' | '));
ok(!errs.length,'konsol hatası yok',errs.join(' | '));await b.close();srv.close();finish('cerceve')})().catch(e=>{console.log('HATA',e);process.exit(1)});
