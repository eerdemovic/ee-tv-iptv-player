// Otagora — birlikte izleme aktarıcısı (Cloudflare Worker + Durable Object).
// Yalnızca küçük eşitleme mesajlarını iletir. Mesaj içeriği kaydedilmez ve günlüğe yazılmaz.
//   POST /room            → {code,key}    yeni oda; key yalnızca ev sahibinde kalır
//   GET  /room/KOD (WS)   → ilk mesaj {t:'hello',key?,name?} olmalı; sunucu {t:'welcome',id,host,hostId,peers} döner
// Gönderen kimliğini ve ev sahipliğini sunucu belirler: istemcinin yazdığı senderId yok sayılır.
const ALPHA='ABCDEFGHJKMNPQRSTUVWXYZ23456789'; // karışan karakterler yok (0/O, 1/I/L)
const LIM={peers:8,msg:4096,rtc:16384,gorusme:6,kamera:4,rate:10,burst:25,life:12*36e5,empty:15*6e4,hello:1e4,code:8};
const HOST=new Set(['load','play','pause','seek','state','room','pong','sub']),GUEST=new Set(['join','ping','leave','buf']);
// Sohbet: k 'e' = emoji sırası, 'h' = hazır mesaj sırası (alıcının dilinde gösterilir), 'm' = yazı. Kaydedilmez, yalnızca o an bağlı olanlara gider
const SAY={e:8,h:6,len:200,rate:1.5,burst:6};
const say=m=>{if(m.k=='e'||m.k=='h')return Number.isInteger(m.v)&&m.v>=0&&m.v<SAY[m.k]?m.v:null;if(m.k!='m'||typeof m.v!='string')return null;
  const s=[...m.v.replace(/[\p{Cc}\p{Cs}\u2028\u2029\u202a-\u202e\u2066-\u2069]+/gu,' ').trim()].slice(0,SAY.len).join('');return s||null};
// Görüşme kurulum mesajı (SDP): yalnızca gerçek SDP satırları; adres yalnızca standart a=extmap satırında olabilir. Ses/görüntü buradan geçmez
const sdp=v=>typeof v=='string'&&v.length<LIM.rtc&&v.startsWith('v=0')&&v.split(/\r?\n/).every(x=>!x||/^[a-z]=/.test(x)&&(/^a=extmap:/.test(x)||!/:\/\//.test(x)));
const SECRET=[/\b[a-z][a-z0-9+.-]*:\/\//i,/\b(user(?:name)?|pass(?:word)?|pwd|token|api_?key|auth)\s*[=:]/i,/\/(live|movie|series|timeshift)\/[^/\s]+\/[^/\s]+\//i];
function secret(o,d=0){if(o==null)return false;if(d>8)return true;if(typeof o=='string')return SECRET.some(r=>r.test(o));if(typeof o!='object')return false;
  return Object.keys(o).some(k=>/^(u|src|stream|user|xt|list|li)$/i.test(k)||/url|pass|token|cred|username/i.test(k)||secret(o[k],d+1))}
const rnd=(n,a)=>{const o=[];while(o.length<n){for(const b of crypto.getRandomValues(new Uint8Array(n*2)))if(b<256-256%a.length&&o.length<n)o.push(a[b%a.length])}return o.join('')};
const sha=async s=>[...new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(s)))].map(b=>b.toString(16).padStart(2,'0')).join('');
const name=s=>String(s||'').replace(/[^\p{L}\p{N} ._-]/gu,'').trim().slice(0,20);
const H={'access-control-allow-origin':'*','access-control-allow-methods':'POST,GET,OPTIONS','cache-control':'no-store'};
// Profil resmi: 'h3' hazır resim, 'f1a2b3c4' fotoğrafın özeti. Fotoğraf saklanmaz; isteyen kişiye, sahibinin cihazından o an iletilir (yalnızca küçük JPEG)
const FOTO=150000,avat=s=>typeof s=='string'&&/^(h[0-7]|f[0-9a-f]{8})$/.test(s)?s:'',foto=v=>v&&typeof v.v=='string'&&v.v.length<=FOTO&&/^\/9j\/[A-Za-z0-9+/]+={0,2}$/.test(v.v)&&Number.isInteger(v.n)&&v.n>=1&&v.n<=24&&Number.isInteger(v.d)&&v.d>=0&&v.d<=10000?{v:v.v,n:v.n,d:v.d}:null;
const js=(o,s=200)=>new Response(JSON.stringify(o),{status:s,headers:{...H,'content-type':'application/json'}});

export default{async fetch(q,env){const u=new URL(q.url);
  if(q.method=='OPTIONS')return new Response(null,{headers:H});
  if(u.pathname=='/')return js({ok:1});
  // İsteğe bağlı Cloudflare hız sınırı (LIMIT bağlaması tanımlıysa): kod deneme ve oda yağmuruna karşı
  if(env.LIMIT){const r=await env.LIMIT.limit({key:q.headers.get('cf-connecting-ip')||'?'});if(!r.success)return js({e:'rate'},429)}
  // Altyazı araması için uygulamanın OpenSubtitles anahtarı (Cloudflare'de OS_KEY gizli değişkeni; tanımlı değilse boş). Özellik şimdilik kapalı: OS_ACIK tanımlanmadan anahtar verilmez
  if(u.pathname=='/alt'&&q.method=='GET')return js({k:env.OS_ACIK?env.OS_KEY||'':''});
  if(u.pathname=='/room'&&q.method=='POST'){const key=rnd(32,ALPHA);for(let i=0;i<3;i++){const code=rnd(LIM.code,ALPHA),r=await env.ROOM.get(env.ROOM.idFromName(code)).init(await sha(key));if(r)return js({code,key})}return js({e:'busy'},503)}
  const m=/^\/room\/([A-Z2-9]+)$/.exec(u.pathname);
  if(m&&m[1].length==LIM.code){if(q.headers.get('upgrade')!='websocket')return js({e:'ws'},426);return env.ROOM.get(env.ROOM.idFromName(m[1])).fetch(q)}
  return js({e:'404'},404)}};

import{DurableObject}from'cloudflare:workers';
export class Room extends DurableObject{
  constructor(c,e){super(c,e);this.c=c;this.b=new Map();c.setWebSocketAutoResponse(new WebSocketRequestResponsePair('p','q'))}
  async init(kh){if(await this.c.storage.get('r'))return false;await this.c.storage.put('r',{kh,end:Date.now()+LIM.life,n:0});await this.c.storage.setAlarm(Date.now()+LIM.empty);return true}
  all(){return this.c.getWebSockets().map(w=>({w,a:w.deserializeAttachment()||{}}))}
  in(){return this.all().filter(x=>x.a.id&&!x.a.out)}
  send(w,o){try{w.send(typeof o=='string'?o:JSON.stringify(o))}catch(e){}}
  peers(){return this.in().map(x=>({id:x.a.id,name:x.a.name,av:x.a.av||'',cr:x.a.cr||0,host:!!x.a.host,c:x.a.cal||0,m:!!x.a.mut}))}
  tell(){const s=JSON.stringify({t:'peers',peers:this.peers()});this.in().forEach(x=>this.send(x.w,s))}
  bye(w,code,why){const a=w.deserializeAttachment()||{};a.out=1;w.serializeAttachment(a);try{w.close(code,why)}catch(e){}}
  async fetch(){const p=new WebSocketPair(),r=await this.c.storage.get('r');
    // Oda yok/dolu: WebSocket istemcisi HTTP kodunu göremediği için bağlantı açılıp nedeniyle kapatılır
    const why=!r||r.end<Date.now()?[4004,'yok']:this.all().filter(x=>!x.a.out).length>=LIM.peers+1?[4008,'dolu']:null;
    if(why){p[1].accept();p[1].close(why[0],why[1]);return new Response(null,{status:101,webSocket:p[0]})}
    this.c.acceptWebSocket(p[1]);p[1].serializeAttachment({at:Date.now()});await this.next();return new Response(null,{status:101,webSocket:p[0]})}
  async next(){const r=await this.c.storage.get('r');if(!r)return;const A=this.all().filter(x=>!x.a.out),n=Date.now(),t=[r.end];if(!A.some(x=>x.a.id))t.push(n+LIM.empty);A.forEach(x=>{if(!x.a.id)t.push(x.a.at+LIM.hello)});await this.c.storage.setAlarm(Math.max(n+50,Math.min(...t)))}
  // Alarm: süresi dolan ya da boş kalan oda silinir; kendini tanıtmayan bağlantı kapatılır
  async alarm(){const r=await this.c.storage.get('r'),n=Date.now();if(!r)return;this.all().forEach(x=>{if(!x.a.id&&!x.a.out&&x.a.at+LIM.hello<=n)this.bye(x.w,4001,'hello')});
    if(r.end<=n||!this.all().some(x=>!x.a.out)){this.all().forEach(x=>this.bye(x.w,4004,'yok'));await this.c.storage.deleteAlarm();await this.c.storage.deleteAll();return}await this.next()}
  ok(w){const n=Date.now();let b=this.b.get(w);if(!b)this.b.set(w,b={k:LIM.burst,t:n,c:SAY.burst,ct:n,r:24,rt:n,f:10,ft:n,ist:new Set()});b.k=Math.min(LIM.burst,b.k+(n-b.t)/1000*LIM.rate);b.t=n;return --b.k>=0}
  okRtc(w){const n=Date.now(),b=this.b.get(w);b.r=Math.min(24,b.r+(n-b.rt)/1000);b.rt=n;if(b.r<1)return false;b.r--;return true}
  okFoto(w){const n=Date.now(),b=this.b.get(w);b.f=Math.min(10,b.f+(n-b.ft)/5000);b.ft=n;if(b.f<1)return false;b.f--;return true}
  // Aktarma sunucusu (TURN) isteğe bağlı: TURN_ID ve TURN_KEY gizli değişkenleri tanımlı değilse boş döner, istemci yalnızca doğrudan bağlantı dener.
  // Kısa ömürlü bilgi yalnızca görüşmeye katılan kişiye, bağlantı başına 10 dakikada bir verilir
  async ice(w,a){if(!this.env.TURN_ID||!this.env.TURN_KEY||Date.now()-(a.ice||0)<6e5)return[];a.ice=Date.now();w.serializeAttachment(a);
    try{const r=await fetch('https://rtc.live.cloudflare.com/v1/turn/keys/'+this.env.TURN_ID+'/credentials/generate-ice-servers',{method:'POST',headers:{authorization:'Bearer '+this.env.TURN_KEY,'content-type':'application/json'},body:'{"ttl":14400}'});return r.ok?(await r.json()).iceServers||[]:[]}catch(e){return[]}}
  // Sohbetin ayrı ve daha dar sınırı: aşan mesaj düşer, kişi odadan atılmaz
  okSay(w){const n=Date.now(),b=this.b.get(w);b.c=Math.min(SAY.burst,b.c+(n-b.ct)/1000*SAY.rate);b.ct=n;if(b.c<1)return false;b.c--;return true}
  async webSocketMessage(w,d){const a=w.deserializeAttachment()||{};if(a.out)return;
    if(typeof d!='string'||d.length>(d.startsWith('{"t":"rtc"')?LIM.rtc+200:d.startsWith('{"t":"fotov"')?FOTO+200:LIM.msg))return this.bye(w,1009,'boyut');if(!this.ok(w))return this.bye(w,4029,'hiz');
    let m;try{m=JSON.parse(d)}catch(e){return this.bye(w,1007,'json')}if(!m||typeof m!='object')return this.bye(w,1007,'json');
    if(!a.id){if(m.t!='hello')return this.bye(w,4001,'hello');if(this.in().length>=LIM.peers)return this.bye(w,4008,'dolu');const r=await this.c.storage.get('r');if(!r)return this.bye(w,4004,'yok');
      const host=typeof m.key=='string'&&m.key.length==32&&await sha(m.key)==r.kh;if(m.key&&!host)return this.bye(w,4003,'anahtar');
      if(host)this.in().forEach(x=>{if(x.a.host)this.bye(x.w,4009,'yeni')}); // ev sahibi yeniden bağlandı: eski bağlantı düşer
      a.id='p'+(++r.n);a.host=host;a.name=name(m.name);a.av=avat(m.av);a.cr=m.cr&7;w.serializeAttachment(a);await this.c.storage.put('r',r);await this.next();
      const P=this.peers();this.send(w,{t:'welcome',id:a.id,host,hostId:(P.find(x=>x.host)||{}).id||null,peers:P,call:this.env.GORUSME_ACIK?1:0});this.tell();return}
    if(m.t=='ben'){if(!this.okFoto(w))return this.send(w,{t:'red',type:'hizli'});a.name=name(m.name);a.av=avat(m.av);a.cr=m.cr&7;w.serializeAttachment(a);this.tell();return}
    // Fotoğraf yalnızca isteyene gider; istenmeden gönderilen düşer
    if(m.t=='foto'){const h=this.in().find(x=>x.a.id==m.to&&x.w!==w&&/^f/.test(x.a.av||''));if(!h||!this.okFoto(w))return;this.b.get(w).ist.add(h.a.id);return this.send(h.w,{t:'foto',id:a.id})}
    if(m.t=='fotov'){const h=this.in().find(x=>x.a.id==m.to&&x.w!==w),b=h&&this.b.get(h.w),v=foto(m.v);if(!b||!v||!b.ist.delete(a.id))return;return this.send(h.w,{t:'fotov',id:a.id,v})}
    if(m.t=='say'){const v=say(m);if(v==null||secret({x:v}))return this.send(w,{t:'red',type:'say'});if(!this.okSay(w))return this.send(w,{t:'red',type:'hizli'});
      const s=JSON.stringify({t:'say',id:a.id,k:m.k,v});this.in().forEach(x=>this.send(x.w,s));return}
    // Görüşme şimdilik kapalı: Cloudflare'de GORUSME_ACIK tanımlanmadan sunucu hiçbir görüşme mesajını iletmez, uygulama düğmelerde "Yakında" gösterir
    if(!this.env.GORUSME_ACIK&&/^(cal|rtc|ice)$/.test(m.t))return this.send(w,{t:'red',type:'gorusme'});
    // Görüşme: c 0 = yok, 1 = sesli, 2 = görüntülü. Kurulum mesajı yalnızca görüşmedeki iki kişi arasında iletilir
    if(m.t=='cal'){const v=m.v===1||m.v===2?m.v:0,L=this.in().filter(x=>x.w!==w&&x.a.cal);if(v&&!a.cal&&L.length+1>LIM.gorusme)return this.send(w,{t:'red',type:'gorusme'});if(v==2&&a.cal!=2&&L.filter(x=>x.a.cal==2).length+1>LIM.kamera){this.send(w,{t:'red',type:'kamera'});a.cal=1}else a.cal=v;a.mut=!!m.m;w.serializeAttachment(a);this.tell();return}
    if(m.t=='rtc'){const h=this.in().find(x=>x.a.id==m.to&&x.w!==w&&x.a.cal);if(!a.cal||!h||m.k!='o'&&m.k!='a'||!sdp(m.v)||!this.okRtc(w))return this.send(w,{t:'red',type:'rtc'});return this.send(h.w,{t:'rtc',id:a.id,k:m.k,v:m.v})}
    if(m.t=='ice')return this.send(w,{t:'ice',s:a.cal?await this.ice(w,a):[]});
    if(!(a.host?HOST:GUEST).has(m.type)||secret(m))return this.send(w,{t:'red',type:String(m.type).slice(0,12)});
    m.senderId=a.id;const s=JSON.stringify(m),P=this.in();
    // Konuk mesajı yalnızca ev sahibine; pong/room yalnızca hedef konuğa; diğer ev sahibi mesajları herkese
    const to=a.host?(m.payload&&m.payload.to):null;P.forEach(x=>{if(x.w!==w&&(a.host?(!to||x.a.id==to):x.a.host))this.send(x.w,s)})}
  async gone(w){this.b.delete(w);const a=w.deserializeAttachment()||{};if(!a.out){a.out=1;try{w.serializeAttachment(a)}catch(e){}}this.tell();await this.next()}
  async webSocketClose(w,c){try{w.close(c>=1000&&c!=1005&&c!=1006?c:1000)}catch(e){}await this.gone(w)}
  async webSocketError(w){await this.gone(w)}
}
