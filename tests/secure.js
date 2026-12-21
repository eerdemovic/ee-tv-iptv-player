// Güvenli saklama Aşama A (sahte Android köprüsüyle; gerçek Keystore yalnızca cihazda doğrulanabilir). Çalıştırma: node tests/secure.js
const {ok,finish,startServer,browser,openApp,until}=require('./lib');
const M3U=U=>`#EXTM3U\n#EXTINF:-1 tvg-id="a" group-title="X",Kanal A\n${U}fx/hls/ok.m3u8\n`;
(async()=>{
  const srv=await startServer((u,q,r)=>{if(u=='/get.php'){r.writeHead(200,{'content-type':'audio/x-mpegurl'});r.end(M3U(srv.url));return true}return false});
  const b=await browser();
  const fake=fail=>({content:`(()=>{const st={};window.__SEC=st;window.__FAIL=${!!fail};window.AndroidBridge={isTv:()=>false,secPut:(k,v)=>{if(window.__FAIL)return false;st[k]='enc:'+btoa(unescape(encodeURIComponent(v)));return true},secGet:k=>st[k]?decodeURIComponent(escape(atob(st[k].slice(4)))):null,secDel:k=>{delete st[k]}}})()`});
  try{
    const {p,errs}=await openApp(b,srv.url,{init:fake(false)});
    ok(await p.evaluate(()=>SEC&&SEC.kind=='android'),'Android köprüsü algılandı');
    const url=srv.url+'get.php?username=gizliKullanici&password=Parola123x&type=m3u';
    await p.evaluate(u=>addUrl('Test listesi',u),url);
    if(!await until(p,()=>S.lists.length==1&&S.secOk==1,null,15000))throw new Error('liste eklenmedi ya da yansıtılmadı '+await p.evaluate(()=>JSON.stringify({n:S.lists.length,ok:S.secOk})));
    const st=await p.evaluate(()=>({keys:Object.keys(__SEC),raw:JSON.stringify(__SEC),dec:SEC.get('list:'+S.lists[0].id),plain:S.lists[0].url}));
    ok(st.keys.length==1&&st.keys[0].startsWith('list:'),'liste bilgisi şifreli depoya yazıldı',JSON.stringify(st.keys));
    ok(JSON.parse(st.dec).url==url&&JSON.parse(st.dec).p=='Parola123x','şifreli depodan geri okunan değer doğru (kullanıcı adı, parola, adres)');
    ok(st.plain==url,'Aşama A: düz metin korunuyor (eski sürüme dönüşte veri kaybı yok)');
    await p.evaluate(()=>openDlg('app'));await p.waitForTimeout(300);
    ok(/şifreli deposunda da saklanıyor \(1 liste\)/.test(await p.evaluate(()=>$('#secN').textContent)),'Ayarlar → Hakkında: durum görünüyor');
    // Yeniden açılışta kayıt korunuyor ve tekrar yazılmıyor
    await p.evaluate(()=>saveNow());await p.reload();await until(p,()=>typeof SEC!='undefined'&&S.secOk==1,null,15000);await p.waitForTimeout(3000);
    ok(await p.evaluate(()=>S.lists.length==1&&S.secOk==1),'yeniden açılışta liste ve doğrulama korunuyor');
    // Liste silinince şifreli kopya da silinir
    await p.evaluate(()=>{openDlg('lists')});await p.waitForTimeout(300);await p.evaluate(()=>document.querySelector('#ls [data-d]').click());
    await until(p,()=>S.lists.length==0,null,5000);await p.waitForTimeout(800);
    ok(await p.evaluate(()=>Object.keys(__SEC).length==0&&!(S.secK||[]).length),'liste silinince şifreli kopya da silindi');
    ok(!/gizliKullanici|Parola123x/.test(await p.evaluate(()=>JSON.stringify(ERRS))),'hata kaydında hesap bilgisi yok');
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
    await p.context().close();
    // Depo yazılamazsa: liste yine eklenir, uyarı gösterilir, hiçbir şey bozulmaz
    const x=await openApp(b,srv.url,{init:fake(true)});
    await x.p.evaluate(u=>addUrl('Test 2',u),url);
    await until(x.p,()=>S.lists.length==1,null,15000);await x.p.waitForTimeout(800);
    ok(await x.p.evaluate(()=>S.lists.length==1&&S.secOk===0&&S.lists[0].url.includes('password=')),'depo hatasında liste korunuyor, durum "yazılamadı" olarak işaretleniyor');
    ok(!x.errs.length,'depo hatasında sayfa hatası yok',x.errs.join(' | '));
  }catch(e){ok(false,'güvenli saklama testi',e.message)}
  await b.close();srv.close();finish('secure');
})();
