// Telefondan (karekodla) liste ekleme: gerçek PairServer sınıfı bilgisayarda çalışır, TV ve telefon sayfaları ayrı tarayıcı pencereleridir.
// Çalıştırma: node tests/telefon.js   (java 11+ ve jsqr gerekir)
const fs=require('fs'),path=require('path'),os=require('os'),net=require('net'),http=require('http'),{execFileSync,spawn}=require('child_process');
const {ROOT,ok,finish,startServer,browser,openApp,until,sleep}=require('./lib');
const jsQR=require(require.resolve('jsqr',{paths:[ROOT,process.env.TEST_DEPS||''].filter(Boolean)}));
const M3U='#EXTM3U\n#EXTINF:-1 group-title="Ulusal",Kanal Bir\nhttp://ornek.test/1.ts\n#EXTINF:-1 group-title="Ulusal",Kanal İki\nhttp://ornek.test/2.ts\n';
const TT='http://kullanici-gizli.test';
(async()=>{
  // Java: proje.sh içindeki sınıf olduğu gibi derlenir
  const D=fs.mkdtempSync(path.join(os.tmpdir(),'eetel-')),src=fs.readFileSync(path.join(ROOT,'proje.sh'),'utf8'),m=/PairServer\.java <<'EEOF'\n([\s\S]*?)\nEEOF\n/.exec(src);
  fs.writeFileSync(path.join(D,'PairServer.java'),m[1]);fs.copyFileSync(path.join(__dirname,'java/PairTest.java'),path.join(D,'PairTest.java'));
  execFileSync('javac',['-d',D,path.join(D,'PairServer.java'),path.join(D,'PairTest.java')],{stdio:['ignore','ignore','inherit']});
  const J=spawn('java',['-cp',D,'com.eetv.app.PairTest',D],{stdio:['ignore','pipe','ignore']});const port=await new Promise(r=>J.stdout.once('data',d=>r(+String(d).trim())));
  let istek=[];const srv=await startServer((u,q,r)=>{if(u=='/liste.m3u'){istek.push(q.url);r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(M3U);return true}
    if(u=='/player_api.php'){istek.push(q.url);const a=/action=(\w+)/.exec(q.url);r.writeHead(200,{'content-type':'application/json'});r.end(JSON.stringify(!a?{user_info:{auth:1,status:'Active'},server_info:{}}:a[1]=='get_live_categories'?[{category_id:'1',category_name:'Ulusal'}]:a[1]=='get_live_streams'?[{num:1,name:'X Kanal',stream_id:5,category_id:'1'}]:[]));return true}});
  const b=await browser();
  const kopru=P=>{const x=(m,b)=>{const r=new XMLHttpRequest();r.open('POST','http://127.0.0.1:'+P+m,false);r.send(b||'');return r.responseText};window._yok=false;
    window.AndroidBridge={isTv:()=>true,pairStart:h=>window._yok?'':x('/start',h),pairReply:j=>{x('/reply',j)},pairStop:()=>{x('/stop')}};setInterval(()=>{for(const e of JSON.parse(x('/ev')))window.onPair&&onPair(e[0],e[1])},150)};
  const ham=(u,txt)=>new Promise(r=>{const U=new URL(u),s=net.connect(+U.port,U.hostname,()=>s.write(txt));let o='';s.on('data',d=>o+=d);s.on('close',()=>r(o));s.on('error',()=>r(o));setTimeout(()=>s.destroy(),3000)});
  const al=u=>new Promise(r=>http.get(u,{agent:false},x=>{let o='';x.on('data',d=>o+=d);x.on('end',()=>r({s:x.statusCode,h:x.headers,o}))}).on('error',()=>r({s:0})));
  try{
    const {c,p,errs}=await openApp(b,srv.url,{init:`(${kopru})(${port})`,viewport:{width:1280,height:720}});await until(p,()=>!document.querySelector('#intro'));await sleep(300);
    ok(await p.evaluate(()=>{const b=document.querySelector('.wel .btn.pri');return b&&b.dataset.menu=='tel'&&/Telefondan ekle/.test(b.textContent)}),'TV karşılama ekranında ilk seçenek telefondan ekleme');
    const ac=async()=>{await p.evaluate(()=>{openDlg('menu')});await p.evaluate(()=>document.querySelector('.mi[data-p=tel]').click());await until(p,()=>document.querySelector('#prQ svg'));await sleep(200);return p.evaluate(()=>TEL.u)};
    let u=await ac();ok(/^http:\/\/(10|172|192)\.[\d.]+:\d+\/[A-Z2-9]{6}$/.test(u),'ev ağı adresi ve 6 karakterlik kod',u);
    ok(await p.evaluate(()=>document.querySelector('#prU').textContent)==u.replace('http://',''),'adres ekranda da yazıyor');
    // Karekodu ekran görüntüsünden oku
    const k=await p.evaluate(async()=>{const s=new XMLSerializer().serializeToString(document.querySelector('#prQ svg')).replace('<svg','<svg width="296" height="296"'),i=new Image();i.src='data:image/svg+xml,'+encodeURIComponent(s);await i.decode();const c=document.createElement('canvas');c.width=c.height=296;const g=c.getContext('2d');g.fillStyle='#fff';g.fillRect(0,0,296,296);g.drawImage(i,0,0);return[...g.getImageData(0,0,296,296).data]});
    const q=jsQR(new Uint8ClampedArray(k),296,296);ok(q&&q.data==u,'karekod okunuyor ve doğru adresi veriyor',q&&q.data);
    ok(await p.evaluate(()=>{const d=document.querySelector('#dlg'),r=d.getBoundingClientRect();return r.top>=0&&r.bottom<=innerHeight&&document.querySelector('#prR').getBoundingClientRect().bottom<=innerHeight}),'pencere TV ekranına sığıyor');
    if(process.env.SS)await p.screenshot({path:process.env.SS+'-tv.png'});
    // 960x540 ölçekli televizyonlar (en yaygın Android TV ölçeği): uzun dillerde ve en uzun adreste kaydırma çubuğu çıkmaz, adres bölünmez
    const dar=await Promise.all(['fr','ru','es','ur'].map(async l=>{const x=await openApp(b,srv.url,{viewport:{width:960,height:540},init:`localStorage.setItem('eetv',JSON.stringify({lang:'${l}'}));window.AndroidBridge={isTv:()=>true,pairStart:()=>'http://192.168.100.200:65535/M88WWW',pairReply(){},pairStop(){}}`});
      await until(x.p,()=>!document.querySelector('#intro'));await x.p.evaluate(()=>{document.querySelectorAll('dialog[open]').forEach(d=>d.close());openDlg('menu');pushPg('tel')});await sleep(400);
      const r=await x.p.evaluate(()=>{const d=document.querySelector('#dlg'),a=document.querySelector('#prU');return[!!document.querySelector('#prQ svg'),d.scrollHeight-d.clientHeight,Math.round(a.offsetHeight/parseFloat(getComputedStyle(a).fontSize)*10)/10,document.querySelector('#prT li').textContent.slice(0,8)]});await x.c.close();return r}));
    ok(dar.every(r=>r[0]&&r[1]<=1&&r[2]<2),'960x540 televizyonda pencere kaydırmadan sığıyor',JSON.stringify(dar));
    // Telefon
    const tc=await b.newContext({viewport:{width:392,height:791},isMobile:true,hasTouch:true,deviceScaleFactor:2,locale:'tr-TR'}),t=await tc.newPage(),te=[];t.on('pageerror',e=>te.push(e.message));t.on('request',r=>{if(!r.url().startsWith(u.split('/').slice(0,3).join('/')))te.push('dış istek '+r.url())});
    await t.goto(u);ok(/Televizyonuna liste ekle/.test(await t.textContent('h1')),'telefonda sayfa açılıyor');await until(p,()=>/Telefon bağlandı/.test(document.querySelector('#prS').textContent));ok(true,'TV telefonun bağlandığını gösteriyor');
    if(process.env.SS)await t.screenshot({path:process.env.SS+'-tel.png'});
    ok(await t.evaluate(()=>document.documentElement.scrollWidth<=innerWidth&&[...document.querySelectorAll('button,input,textarea')].filter(x=>x.offsetParent).every(x=>x.getBoundingClientRect().height>=44)),'telefonda taşma yok, dokunma alanları yeterli');
    await t.tap('#go');ok(/doldur/.test(await t.textContent('#st')),'boş gönderilemiyor');
    // hatalı adres → iki ekranda da anlaşılır hata, pencere açık kalıyor
    await t.fill('#u',srv.url+'nf/yok.m3u');await t.tap('#go');await until(t,()=>document.querySelector('#st').className=='er',null,15000);ok(/404/.test(await t.textContent('#st'))&&await p.evaluate(()=>/404/.test(document.querySelector('#prS').textContent)&&document.querySelector('#dlg').open),'hatalı adres telefonda ve TV\'de açıklanıyor',await t.textContent('#st'));
    // M3U bağlantısı (araya boşluk ve satır sonu girmiş hâliyle)
    await t.fill('#u',' '+srv.url+'liste.m3u?username=ali&\npassword=gizli ');await t.fill('#a','Evdeki <b>liste</b>');await t.tap('#go');await until(t,()=>document.querySelector('#st').className=='ok',null,15000);
    ok(/2 öğe/.test(await t.textContent('#st')),'telefonda sonuç görünüyor',await t.textContent('#st'));const l=await p.evaluate(()=>({n:S.lists.length,a:S.lists[0].name,u:S.lists[0].url,x:S.lists[0].xt,d:document.querySelector('#dlg').open}));
    ok(l.n==1&&l.a=='Evdeki <b>liste</b>'&&/password=gizli$/.test(l.u)&&l.x&&l.x.u=='ali','liste TV\'ye doğru bilgilerle eklendi',JSON.stringify(l).replace(/gizli/g,'*'));ok(!l.d,'TV\'de pencere kapanıyor');
    ok((await al(`http://127.0.0.1:${port}/tmp`)).o=='false','geçici dosya siliniyor');
    await until(p,()=>!TEL.busy,null,12000);await sleep(300);const kp=await al(u);ok(kp.s==0,'iş bitince sayfa kapanıyor, eski karekod çalışmıyor',kp.s+' '+await p.evaluate(()=>JSON.stringify(TEL)));ok(!te.length,'telefon: hata ve dış istek yok',te.join('|'));
    // Xtream + dosya
    u=await ac();await t.goto(u);await t.tap('[data-t=xt]');await t.fill('#s',srv.url.replace('http://','').replace(/\/$/,''));await t.fill('#n','veli');await t.fill('#w','şifre 1');await t.tap('#go');await until(t,()=>document.querySelector('#st').className=='ok',null,15000);
    ok(await p.evaluate(()=>{const x=S.lists[1];return S.lists.length==2&&x.xt.u=='veli'&&x.xt.p=='şifre 1'&&/^http:\/\//.test(x.xt.s)}),'Xtream hesabı ekleniyor (http:// kendiliğinden tamamlanıyor)');
    await until(p,()=>!TEL.busy,null,12000);u=await ac();await t.goto(u);await t.tap('[data-t=file]');let B=M3U;for(let i=0;i<60000;i++)B+=`#EXTINF:-1 group-title="G${i%50}",Kanal ${i}\nhttp://ornek.test/${i}.ts\n`;await t.setInputFiles('#d',{name:'büyük.m3u',mimeType:'audio/x-mpegurl',buffer:Buffer.from(B)});await t.tap('#go');await until(t,()=>document.querySelector('#st').className=='ok',null,30000);
    ok(await p.evaluate(()=>S.lists.length==3&&S.lists[2].name=='büyük.m3u'&&S.lists[2].cnt==60002),'60 bin kanallık dosya telefondan ekleniyor',await p.evaluate(()=>JSON.stringify([S.lists[2].name,S.lists[2].cnt])));
    // Güvenlik
    await until(p,()=>!TEL.busy,null,12000);u=await ac();const kok=u.slice(0,u.lastIndexOf('/')),H=new URL(u).host;
    ok((await al(kok+'/')).s==404&&(await al(kok+'/ABCDEF')).s==404,'kod bilinmeden sayfa açılmıyor');const g=await al(u.toLowerCase());ok(g.s==200,'kod küçük harfle de yazılabiliyor');
    ok(/default-src 'none'/.test(g.h['content-security-policy']||'')&&g.h['cache-control']=='no-store'&&!g.h['access-control-allow-origin'],'telefon sayfası dış kaynağa kapalı');ok(!/["'=>](ali|gizli|veli)|username=ali|password=gizli/.test(g.o),'sayfada kayıtlı hesap bilgisi yok');
    ok((await al(u+'/d')).s==404,'gelen bilgi ağdan geri okunamıyor');ok(/^HTTP\/1.1 413/.test(await ham(u,`POST /${u.split('/').pop()} HTTP/1.1\r\nHost: ${H}\r\nContent-Length: 999999999\r\n\r\n`)),'aşırı büyük gönderim reddediliyor');
    await ham(u,'GET /'+'a'.repeat(9000)+' HTTP/1.1\r\n\r\n');ok((await al(u)).s==200,'bozuk istek sunucuyu düşürmüyor');
    for(let i=0;i<45;i++)await al(kok+'/YANLS'+i%10);ok((await al(u)).s==0,'kod deneyen olursa sayfa kapanıyor');await sleep(400);ok(await p.evaluate(()=>/süresi doldu/.test(document.querySelector('#prS').textContent)),'TV yenilemeyi öneriyor');
    await p.evaluate(()=>document.querySelector('#prR').click());await sleep(300);const u2=await p.evaluate(()=>TEL.u);ok(u2!=u&&(await al(u2)).s==200,'yenileyince yeni kod');await p.evaluate(()=>window.onBack());await sleep(300);ok((await al(u2)).s==0,'geri tuşuyla sayfa kapanıyor');
    // Ağ yok + diller
    await p.evaluate(()=>{window._yok=true;document.querySelector('.mi[data-p=tel]').click()});ok(await p.evaluate(()=>document.querySelector('#prW').hidden&&/ev ağına bağlı görünmüyor/.test(document.querySelector('#prS').textContent)),'ağ yoksa açıklama yazıyor');
    ok(!errs.length,'TV: sayfa hatası yok',errs.join('|'));await c.close();
    // Çeviri: telefon sayfasındaki ve TV penceresindeki her cümle 10 dilde var
    {const h=fs.readFileSync(path.join(ROOT,'index.html'),'utf8'),I=(()=>{const w={};new Function('window',/<script>(window\.I18N=[\s\S]*?)<\/script>/.exec(h)[1].split('\n')[0])(w);return w.I18N})(),pg=h.slice(h.indexOf('function prPage('),h.indexOf('function prPhone(')),tv=h.slice(h.indexOf('id="pg-tel"'),h.indexOf('id="pg-m3u"')),js=h.slice(h.indexOf('function prOpen('),h.indexOf('function prEnd('));
      const K=new Set([...pg.matchAll(/[tT]\('([^']+)'\)/g),...tv.matchAll(/>([^<>]{4,})</g),...js.matchAll(/prSay\((?:u\?)?'([^']+)'/g)].map(x=>x[1].trim()).filter(Boolean)),ek=[];for(const l in I)for(const k of K)if(!I[l][k])ek.push(l+':'+k);ok(K.size>20&&Object.keys(I).length==10&&!ek.length,'bütün metinler 10 dilde çevrili ('+K.size+')',ek.slice(0,6).join(' | '))}
  }catch(e){ok(false,'beklenmeyen hata',e.stack||e.message)}
  J.kill();fs.rmSync(D,{recursive:true,force:true});await b.close();srv.close();finish('telefon');
})();
