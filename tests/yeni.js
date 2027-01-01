// Yeni bölüm / serinin yeni filmi, devam et, Android bildirim köprüsü. Çalıştırma: node tests/yeni.js
const {ok,finish,startServer,browser,openApp,until}=require('./lib');
const kopru=tv=>`window.BL={r:null,dizi:null,sec:{},izin:0};window.AndroidBridge={isTv:()=>${tv},nvPlay(){},nvOk:()=>false,pairStart:()=>"",pairStop(){},pairReply(){},bilKur(j){BL.r=j},bilDizi(b){BL.dizi=b},bilYeni:()=>false,bilIzin(){BL.izin++;return ${tv}?'tv':'ok'},secPut(k,v){BL.sec[k]=v;return true},secGet:k=>BL.sec[k]||null,secDel(k){delete BL.sec[k]}};`;
(async()=>{
  const d={ep:{'1':[{id:11,episode_num:1,title:'A'},{id:12,episode_num:2,title:'B'},{id:13,episode_num:3,title:'C'}]},t:100,film:['Kaptan Kara (2009)','Kaptan Kara 2 (2012)','Yalnız Film (2015)'],n:0,bozuk:0};
  const srv=await startServer((u,q,r)=>{const Q=new URL(q.url,'http://x').searchParams;if(u!='/player_api.php')return false;const a=Q.get('action');let o=[];
    if(a=='get_series_categories')o=[{category_id:'1',category_name:'Dizi'},{category_id:'9',category_name:'XXX Adult'}];else if(a=='get_vod_categories')o=[{category_id:'1',category_name:'Film'}];
    else if(a=='get_series')o=[{series_id:5,name:'Uzun Yol',category_id:'1',last_modified:d.t,cover:''},{series_id:6,name:'Gizli',category_id:'9',last_modified:d.t,cover:''}];
    else if(a=='get_vod_streams')o=d.film.map((n,i)=>({stream_id:100+i,name:n,category_id:'1',added:1000+i,container_extension:'mp4'}));
    else if(a=='get_series_info'){d.n++;if(d.bozuk){r.writeHead(500);r.end();return true}o={info:{},episodes:d.ep}}else if(!a)o={user_info:{}};
    r.writeHead(200,{'content-type':'application/json'});r.end(JSON.stringify(o));return true});
  const b=await browser();
  const ekle=p=>p.evaluate(s=>{const l={id:'x1',name:'Xt',xt:{s,u:'ali',p:'gizli'},t:0,auto:1};S.lists.push(l);S.actL=l.id;save();return refresh(l,true).then(()=>tazele())},srv.url.replace(/\/$/,''));
  try{
    const {p,errs}=await openApp(b,srv.url,{init:kopru(false),viewport:{width:390,height:844}});
    await until(p,()=>!document.querySelector('#intro'),null,20000);
    await ekle(p);if(!await until(p,()=>IX&&IX.series.all.length>0))throw new Error('liste yüklenmedi');
    // bir bölüm ve bir film izlenmiş
    await p.evaluate(async()=>{const x=IX.series.all.find(x=>x.sid==5);openDetail(x);const j=await fetchInfo(x);await new Promise(r=>setTimeout(r,200));const [a,c]=DEPS;S.lastEp[x.key]={s:1,e:1,k:a.key};rows=DEPS.slice();keepEp(a);S.rec=[a.key];$('#det').close();window.A1=a;window.A2=c;
      const y=IX.series.all.find(x=>x.sid==6);S.fav.push(y.key);const f=IX.movie.all.find(x=>/Kaptan/.test(x.n));S.rec.push(f.key);S.seen={[f.key]:1}});
    let r=await p.evaluate(()=>{S.pos[A1.key]=600;S.dur[A1.key]=2400;goPage('home');renderPage('home',true);const h=$('#v-home .hero .hin');return{c:contList().map(x=>x.meta&&x.meta.ep),t:h.textContent,w:h.querySelector('.hcp i').style.width,b:!!h.querySelector('[data-hc]')}});
    ok(r.c[0]==1&&/Kaldığın yerden devam et.*Uzun Yol.*S1 · B1.*30 dk kaldı/.test(r.t)&&r.w=='25%'&&r.b,'açılışta en üstte yarım kalan bölüm, kalan süre ve ilerleme',JSON.stringify(r));
    r=await p.evaluate(()=>{markSeen(A1);delete S.pos[A1.key];const c=contList();renderPage('home',true);return{c:c.map(x=>x.meta&&x.meta.ep),t:$('#v-home .hero .hin').textContent,kayit:!!S.epm[A2.key]}});
    ok(r.c[0]==2&&/Sıradaki bölüm/.test(r.t)&&r.kayit,'bölüm bitince sıradaki bölüm öneriliyor',JSON.stringify(r));
    await p.evaluate(()=>$('#v-home [data-hc]').click());ok(await until(p,()=>full&&cur&&cur.meta&&cur.meta.ep==2),'“İzle” sıradaki bölümü doğrudan açıyor');
    // izin sorusu
    await p.evaluate(()=>setFull(false));ok(await until(p,()=>$('#blD').open,null,5000),'bölüm izlendikten sonra bildirim izni soruluyor');
    await p.evaluate(()=>{stopAll();$('#blH').click()});await p.waitForTimeout(900);
    r=await p.evaluate(()=>({b:S.bil,d:BL.dizi,s:BL.sec.bil_dizi}));ok(r.b===0&&r.d===false&&!r.s,'“Şimdi değil” deyince arka plan kontrolü kurulmuyor',JSON.stringify(r));
    // ilk bakış: yalnızca kayıt
    await p.evaluate(()=>yeniBak());r=await p.evaluate(()=>({y:(S.yeni||[]).length,k:Object.values(S.tk),m:S.tm,gz:IX.series.all.some(x=>x.sid==6&&S.tk[x.key])}));
    ok(r.y==0&&r.k.length==1&&r.k[0].e==3&&!r.gz&&Object.values(r.m)[0].length==1,'ilk bakışta listede zaten olanlar yeni sayılmıyor; kilitli içerik izlenmiyor',JSON.stringify(r));
    // bildirim açılınca
    await p.evaluate(()=>bilSec(1));await p.waitForTimeout(900);r=await p.evaluate(()=>({d:BL.dizi,s:JSON.parse(BL.sec.bil_dizi||'[]'),r:BL.r}));
    ok(r.d===true&&r.s.length==1&&r.s[0].e==3&&/series_id=5/.test(r.s[0].u),'günlük kontrol listesi şifreli depoya yazılıyor',JSON.stringify({d:r.d,n:r.s.length}));
    // değişiklik yok → istek de yok
    let n0=d.n;await p.evaluate(()=>yeniBak());ok(d.n==n0,'değişmeyen dizi için sağlayıcıya yeniden istek gitmiyor',d.n-n0);
    // sağlayıcı hata verince yanlış bildirim yok
    d.t=150;d.bozuk=1;await ekle0(p);await p.evaluate(()=>yeniBak());ok(await p.evaluate(()=>!(S.yeni||[]).length&&Object.values(S.tk)[0].e==3),'sağlayıcı hata verince kayıt bozulmuyor');d.bozuk=0;
    // yeni bölüm + yeni film
    d.t=200;d.ep['1'].push({id:14,episode_num:4,title:'D'});d.film.push('Kaptan Kara 3 (2026)','Kaptan Kara 2 4K','Kaptan Mor 2 (2026)','Yalnız Film 9 (2026)');
    await ekle0(p);await p.evaluate(()=>{goPage('home',false);return yeniBak()});
    r=await p.evaluate(()=>({y:S.yeni.map(y=>[y.t,dn(findItem(y.k)),y.s,y.e]),h:$('#hYn').textContent,t:$('#toast').textContent}));
    ok(r.y.length==2&&r.y.some(y=>y[0]=='ep'&&y[3]==4)&&r.y.some(y=>y[0]=='mv'&&y[1]=='Kaptan Kara 3'),'yeni bölüm ve serinin yeni filmi bulunuyor; farklı kalite ve alakasız film sayılmıyor',JSON.stringify(r.y));
    ok(/Senin için yeni/.test(r.h)&&/Yeni bölüm · S1 B4/.test(r.h)&&/Serinin yeni filmi/.test(r.h)&&/yeni gelenler/.test(r.t),'ana sayfada “Senin için yeni” satırı ve açılış duyurusu',JSON.stringify(r));
    await p.evaluate(()=>yeniBak());ok(await p.evaluate(()=>S.yeni.length==2),'aynı yenilik iki kez eklenmiyor');
    await p.evaluate(()=>openDetail(findItem(S.yeni.find(y=>y.t=='ep').k)));r=await p.evaluate(()=>({n:S.yeni.length,h:/Uzun Yol/.test($('#hYn').textContent)}));ok(r.n==1&&!r.h,'açılan içerik satırdan kalkıyor',JSON.stringify(r));await p.evaluate(()=>$('#det').close());
    // hatırlatıcı → Android
    r=await p.evaluate(async()=>{const c={k:'live',n:'Kanal',g:'Ulusal',key:'x1:http://s/live/ali/gizli/1.ts',id:'c'};MAP.set(c.key,c);const a={s:Date.now()+36e5,e:Date.now()+72e5,t:'Akşam Filmi'};remSet(c,a);const t=$('#toast').textContent;await new Promise(r=>setTimeout(r,800));const j=BL.r;remSet(c,a);await new Promise(r=>setTimeout(r,800));return{j,t,son:BL.r}});
    ok(/Akşam Filmi/.test(r.j)&&!/gizli|http/.test(r.j)&&/bildirim gelir/.test(r.t)&&r.son=='[]','hatırlatıcı Android’e adres ve hesap bilgisi olmadan gidiyor, kaldırınca siliniyor',JSON.stringify(r));
    r=await p.evaluate(()=>{const c=[...MAP.values()].find(x=>x.k=='live');S.rem=[{k:c.key,s:Date.now()-9e6,e:Date.now()-1e6,t:'Maç'}];remTick();return{t:$('#toast').textContent,n:S.rem.length,d:$('#rmD').open}});ok(/Kaçırdığın program: Maç/.test(r.t)&&!r.n&&!r.d,'uygulama kapalıyken kaçan program açılışta söyleniyor',JSON.stringify(r));
    // liste silinince adres de silinir
    await p.evaluate(()=>{S.lists=[];save();return tazele()});await p.waitForTimeout(900);ok(await p.evaluate(()=>!BL.sec.bil_dizi&&BL.dizi===false),'liste silinince şifreli dizi listesi ve günlük kontrol de kalkıyor');
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
    // büyük katalog: film taraması arayüzü dondurmamalı
    r=await p.evaluate(async()=>{const A=[];for(let i=0;i<50000;i++)A.push({k:'movie',n:'Kaptan Film '+i+' (2001)',g:'Film',li:'z',key:'z:'+i,u:'u'+i});ITEMS=A;MAP=new Map(A.map(x=>[x.key,x]));IX=buildIndex();S.rec=['z:3','z:4'];S.seen={};let m=0,l=performance.now(),s=0;const y=yeniFilm().then(()=>s=1);while(!s){await new Promise(r=>setTimeout(r,0));const n=performance.now();m=Math.max(m,n-l);l=n}return m});
    console.log(`  bilgi: 50.000 filmde seri taraması, en uzun bekletme ${r.toFixed(0)} ms`);ok(r<80,'50.000 filmde tarama arayüzü dondurmuyor (sınır 80 ms)',r);
    await p.context().close();
    const q=await openApp(b,srv.url,{init:kopru(true)});await until(q.p,()=>!document.querySelector('#intro'),null,20000);ok(await q.p.evaluate(()=>!BILN&&bilIzin()=='tv'),'televizyonda arka plan bölüm kontrolü sorulmuyor');
    await q.p.context().close();
    const w=await openApp(b,srv.url,{init:`window.BD=[];window.EEDesktop={notify:(a,b)=>BD.push(a+'|'+b),bg:{on:true,start:false,arka:true},bgSet:(k,v)=>Promise.resolve({on:k=='on'?v:true,start:k=='start'&&v}),bgTxt(){},onBgShow(f){window.GOSTER=f}}`});
    await ekle(w.p);await until(w.p,()=>IX);r=await w.p.evaluate(()=>{const o={i:!$('#intro'),a:ARKA};const c={k:'live',n:'Kanal',g:'Ulusal',key:'x1:k',id:'c',li:'x1'};MAP.set(c.key,c);window.OD=false;document.hasFocus=()=>OD;const t=Date.now();S.rem=[{k:c.key,s:t+3e4,e:t+36e5,t:'Akşam Filmi'}];remTick();o.erken=BD.length+($('#rmD').open?1:0);S.rem[0].s=t-1;remTick();remTick();o.b=BD.slice();o.d=$('#rmD').open;ARKA=false;OD=true;remTick();o.son=$('#rmD').open;return o});
    ok(r.i&&r.a&&r.erken==0&&r.b.length==1&&/Akşam Filmi\|Kanal/.test(r.b[0])&&!r.d&&r.son,'Windows arka planda: animasyon yok, program başlayınca tek bildirim, pencere açılınca “Kanala geç”',JSON.stringify(r));
  }catch(e){ok(false,'yeni içerik testi',e.stack)}
  await b.close();srv.close();finish('yeni');
  function ekle0(p){return p.evaluate(()=>refresh(S.lists[0],true).then(()=>tazele()))}
})();
