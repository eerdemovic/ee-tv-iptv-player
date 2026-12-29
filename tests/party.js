// Birlikte izleme sunucusu: gerçek workerd (wrangler dev) üzerinde WebSocket ile. Çalıştırma: WRANGLER=<wrangler yolu> node tests/party.js
const path=require('path'),fs=require('fs'),os=require('os'),{spawn}=require('child_process'),{ROOT,ok,finish,sleep}=require('./lib');
const PORT=8790+Math.floor(Math.random()*200),B='http://127.0.0.1:'+PORT;
async function sunucu(sinir=1000){const w=process.env.WRANGLER||'wrangler',D=fs.mkdtempSync(path.join(os.tmpdir(),'eeparty-'));fs.copyFileSync(path.join(ROOT,'party/worker.js'),path.join(D,'worker.js'));fs.writeFileSync(path.join(D,'wrangler.toml'),fs.readFileSync(path.join(ROOT,'party/wrangler.toml'),'utf8').replace(/limit = \d+/,'limit = '+sinir));const P=spawn(w,['dev','--port',String(PORT),'--ip','127.0.0.1','--local','--inspector-port','0','--persist-to',path.join(D,'d')],{cwd:D,detached:true,stdio:['ignore','pipe','pipe'],env:{...process.env,CI:'1',WRANGLER_SEND_METRICS:'false'}});let log='';P.stdout.on('data',d=>log+=d);P.stderr.on('data',d=>log+=d);
  for(let i=0;i<60;i++){try{if((await fetch(B+'/')).ok)break}catch(e){}await sleep(500);if(i==59)throw new Error('sunucu açılmadı: '+log.slice(-600))}return{B,kapat(){try{process.kill(-P.pid)}catch(e){}fs.rmSync(D,{recursive:true,force:true})}}}
function bag(code,hello){return new Promise(res=>{const w=new WebSocket(B.replace('http','ws')+'/room/'+code),o={w,m:[],kapandi:null,yolla:x=>w.send(typeof x=='string'?x:JSON.stringify(x)),al:t=>o.m.filter(x=>x.t==t||x.type==t)};w.onmessage=e=>o.m.push(e.data=='q'?{t:'q'}:JSON.parse(e.data));w.onclose=e=>{o.kapandi=e.code;res(o)};w.onopen=()=>{if(hello)o.yolla({t:'hello',...hello});setTimeout(()=>res(o),250)}})}
module.exports={sunucu,bag};
if(require.main===module)(async()=>{const s=await sunucu();try{
  const oda=async()=>(await fetch(B+'/room',{method:'POST'})).json();const {code,key}=await oda();ok(/^[A-Z2-9]{8}$/.test(code)&&!/[OIL01]/.test(code)&&key.length==32,'oda açılıyor, kod okunaklı',code);
  ok((await bag('ZZZZ2222',{})).kapandi==4004,'olmayan oda nedeniyle kapanıyor');ok((await fetch(B+'/room/abc')).status==404,'bozuk kod reddediliyor');
  const h=await bag(code,{key,name:'Ev <b>x</b>'}),k=await bag(code,{name:'Konuk'});
  ok(h.al('welcome')[0].host===true&&k.al('welcome')[0].host===false&&k.al('welcome')[0].hostId==h.al('welcome')[0].id,'ev sahibi anahtarla tanınıyor');ok(h.al('peers').pop().peers.length==2&&!/[<>]/.test(JSON.stringify(h.al('peers'))),'katılımcı listesi temiz');
  ok((await bag(code,{key:'A'.repeat(32)})).kapandi==4003,'yanlış ev sahibi anahtarı reddediliyor');
  h.yolla({type:'play',senderId:'p99',seq:1,payload:{pos:5}});await sleep(150);ok(k.al('play').length==1&&k.al('play')[0].senderId==h.al('welcome')[0].id,'mesaj iletiliyor, gönderen kimliğini sunucu yazıyor');
  k.yolla({type:'pause',senderId:h.al('welcome')[0].id,seq:9,payload:{}});await sleep(150);ok(!h.al('pause').length&&k.al('red').length==1,'konuk, ev sahibi gibi davranamıyor');
  h.yolla({type:'load',payload:{content:{title:'http://a.test/live/u/p/1.ts'}}});h.yolla({type:'load',payload:{password:'x'}});await sleep(150);ok(!k.al('load').length&&h.al('red').length==2,'adres veya hesap bilgisi içeren mesaj sunucudan geçmiyor');
  const k2=await bag(code,{name:'İki'});k.yolla({type:'ping',payload:{t0:1}});await sleep(100);ok(h.al('ping').length==1&&!k2.al('ping').length,'konuk mesajı yalnızca ev sahibine gidiyor');
  h.yolla({type:'pong',payload:{to:k.al('welcome')[0].id}});await sleep(100);ok(k.al('pong').length==1&&!k2.al('pong').length,'yanıt yalnızca hedefe gidiyor');
  k.yolla('p');await sleep(100);ok(k.al('q').length==1,'bağlantı yoklaması yanıtlanıyor');
  const h2=await bag(code,{key,name:'Ev'});await sleep(150);ok(h.kapandi==4009&&h2.al('welcome')[0].host,'ev sahibi yeniden bağlanınca eski bağlantı düşüyor');
  k2.yolla('x'.repeat(5000));await sleep(150);ok(k2.kapandi==1009,'büyük mesaj kesiliyor');const k3=await bag(code,{});for(let i=0;i<60&&k3.w.readyState==1;i++)k3.yolla({type:'ping',payload:{}});await sleep(300);ok(k3.kapandi==4029,'mesaj yağmuru kesiliyor');
  const D=[];for(let i=0;i<9;i++)D.push(await bag(code,{}));ok(D.filter(x=>x.kapandi==4008).length==3&&D.filter(x=>!x.kapandi).length==6,'oda 8 kişiyle sınırlı',D.map(x=>x.kapandi).join());
  const x=await bag(code,null);x.yolla({type:'play'});await sleep(150);ok(x.kapandi!=null,'kendini tanıtmayan bağlantı kapanıyor',String(x.kapandi));
  const o2=await oda(),y=await bag(o2.code,{});ok(y.al('welcome')[0].peers.length==1&&y.al('welcome')[0].hostId===null,'odalar birbirinden ayrı');
}catch(e){ok(false,'beklenmeyen hata',e.stack)}s.kapat();try{const z=await sunucu(20);const r=[];for(let i=0;i<30;i++)r.push((await fetch(B+'/room',{method:'POST'})).status);ok(r.slice(0,15).every(x=>x==200)&&r.slice(-3).every(x=>x==429),'aynı adresten istek yağmuru sınırlanıyor (kod deneme koruması)',r.join());z.kapat()}catch(e){ok(false,'hız sınırı',e.message)}finish('party');process.exit()})();
