// 3 listenin de süresi dolmuşken açılış: etkin liste kaç kez yeniden yükleniyor?
const {ac,rend,reset,until,sleep}=require('./ortak');
(async()=>{const a=await ac(process.env.HTML||'index.html'),{p,srv}=a;for(let i=1;i<=3;i++)await p.evaluate(async([s,u])=>{const c={s,u,p:'x'};await ingest({xt:c},u,{xt:c})},[srv.url.replace(/\/$/,''),'hesap'+i]);
await p.evaluate(()=>{S.lists.forEach(l=>l.t=0);saveNow()});await a.go();await until(p,()=>itemsReady);reset();
await p.evaluate(()=>{window._n=0;window._k=[];const o=loadItems;window.loadItems=async()=>{_n++;return o()};let l=performance.now();const f=()=>{const n=performance.now();if(n-l>50)_k.push(Math.round(n-l));l=n;setTimeout(f,5)};f()});
await until(p,()=>S.lists.every(l=>l.t>0),null,60000);await sleep(2500);console.log('açılış yenilemesi: loadItems',await p.evaluate(()=>_n),'kez; 50ms üstü ana iş parçacığı kilitleri',JSON.stringify(await p.evaluate(()=>_k)),'tepe RSS',rend().hwm.toFixed(0),a.errs.join('|'));await a.kap();process.exit()})().catch(e=>{console.log('HATA',e.message);process.exit(1)})
