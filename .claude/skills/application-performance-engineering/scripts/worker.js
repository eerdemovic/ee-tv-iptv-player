// 4 liste eklendikten sonra belleğin zaman içindeki seyri. Eski ve yeni sürümü aynı saniyelerde karşılaştır (HTML=...)
const {ac,rend,sleep}=require('./ortak');
(async()=>{const a=await ac(process.env.HTML||'index.html'),{p,srv}=a;for(let i=1;i<=4;i++)await p.evaluate(async([s,u])=>{const c={s,u,p:'x'};await ingest({xt:c},u,{xt:c})},[srv.url.replace(/\/$/,''),'hesap'+i]);
const o=[],t0=Date.now();for(const t of [0,4,8,12,20,30]){await sleep(Math.max(0,t0+t*1000-Date.now()));o.push(t+'s:'+rend().anon.toFixed(0))}
console.log('anon MB',o.join(' '),'| Worker açık:',await p.evaluate(()=>!!W),a.errs.join('|'));await a.kap();process.exit()})().catch(e=>{console.log('HATA',e.message);process.exit(1)})
