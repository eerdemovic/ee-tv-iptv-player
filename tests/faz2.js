// Faz 2: yıl/tür filtresi. Çalıştırma: node tests/faz2.js
const {ok,finish,startServer,browser,openApp,until}=require('./lib');
(async()=>{
  const srv=await startServer(()=>false);const b=await browser();
  try{
    const {p,errs}=await openApp(b,srv.url);
    // Xtream ayrıştırma: yıl ve tür yalnızca sunucu verirse saklanır
    const xp=await p.evaluate(()=>{const r=xtParse({s:'http://h',u:'u',p:'p'},['[]','[]','[{"category_id":"1","category_name":"F"}]',JSON.stringify([{name:'A',stream_id:1,category_id:'1',year:'2019',genre:'Dram, Aksiyon'},{name:'B',stream_id:2,category_id:'1'}]),'[{"category_id":"2","category_name":"D"}]',JSON.stringify([{name:'S',series_id:3,category_id:'2',releaseDate:'2021-05-01',genre:'Komedi'}])]);return r.map(x=>[x.n,x.y||'',x.ge||''])});
    ok(JSON.stringify(xp)==JSON.stringify([['A','2019','Dram, Aksiyon'],['B','',''],['S','2021','Komedi']]),'Xtream yıl/tür okunuyor, olmayan uydurulmuyor',JSON.stringify(xp));
    // Bilgi olan liste: filtreler görünür ve çalışır
    const r=await p.evaluate(()=>{const it=[];for(let i=0;i<20;i++)it.push({k:'movie',key:'m'+i,n:'Film '+i+' ('+(1995+i*1.5|0)+')',ge:i%2?'Dram':'Aksiyon, Dram'});openGrid('Test',it);
      const Y=$('#gYr'),G=$('#gGe'),vis=[Y.style.display!='none',G.style.display!='none'];const yo=[...Y.options].map(o=>o.textContent),go=[...G.options].map(o=>o.value);
      Y.value='2000';gridShow();const n1=$('#gN').textContent;G.value='Aksiyon';gridShow();const n2=$('#gN').textContent;Y.value='';G.value='';gridShow();const n3=$('#gN').textContent;
      return{vis,yo,go,n1,n2,n3}});
    ok(r.vis[0]&&r.vis[1],'bilgi varsa yıl ve tür seçimi görünür',JSON.stringify(r));
    ok(r.n1.startsWith('6 ')&&r.n2.startsWith('3 ')&&r.n3.startsWith('20 '),'yıl ve tür filtresi doğru sayıda içerik bırakıyor',JSON.stringify([r.n1,r.n2,r.n3]));
    ok(r.go.join()==',Aksiyon,Dram','türler virgülle ayrılıp tekilleştiriliyor',r.go.join());
    // Bilgi olmayan liste: filtreler gizli
    const h=await p.evaluate(()=>{const it=[];for(let i=0;i<20;i++)it.push({k:'movie',key:'x'+i,n:'Film '+i});openGrid('Boş',it);return[$('#gYr').style.display,$('#gGe').style.display]});
    ok(h[0]=='none'&&h[1]=='none','bilgi yoksa filtreler gösterilmiyor',JSON.stringify(h));
    ok(!errs.length,'sayfa hatası yok',errs.join(' | '));
  }catch(e){ok(false,'Faz 2 testi',e.message)}
  await b.close();srv.close();finish('faz2');
})();
