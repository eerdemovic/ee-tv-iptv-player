const {ac,rend,reset,until,sleep}=require('./ortak');
(async()=>{const v=process.argv[2]||'index.html',a=await ac(v),{p,srv}=a;let r=rend();console.log(v,'boş anon',r.anon.toFixed(0));
for(let i=1;i<=4;i++){reset();const t=await p.evaluate(async([s,u])=>{const t=performance.now();const c={s,u,p:'x'};const r=await ingest({xt:c},u,{xt:c});return{ms:Math.round(performance.now()-t),r}},[srv.url.replace(/\/$/,''),'hesap'+i]).catch(e=>({hata:e.message.split('\n')[0]}));
const pk=rend();await sleep(6000);r=rend();console.log(v,i+'. liste',JSON.stringify(t),'tepe RSS',pk.hwm.toFixed(0),'sonra RSS',r.rss.toFixed(0),'anon',r.anon.toFixed(0),'ITEMS',await p.evaluate(()=>ITEMS.length).catch(()=>'-'),a.errs.join('|'))}
await a.kap();process.exit()})().catch(e=>{console.log('HATA',e.message);process.exit(1)})
