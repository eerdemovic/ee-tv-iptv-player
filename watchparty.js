// Otagora — Birlikte izleme çekirdeği. Sunucu: party/worker.js · Arayüz: partyui.js
//
// Güvenlik kuralı: IPTV hesap bilgisi, liste adresi, yayın adresi veya token hiçbir katılımcıya / aktarıma gönderilmez.
// İçerik yalnızca ContentIdentity (tür, ad, yıl, sezon/bölüm, tvg-id) ile tanımlanır; her mesaj gönderilmeden önce denetlenir.
// Senkron "sıfır gecikme" garantisi vermez: küçük kaymalar oynatma hızıyla, büyük kaymalar kontrollü atlama ile düzeltilir.
(function(root,factory){const M=factory();if(typeof module=='object'&&module.exports)module.exports=M;else root.EEWatchParty=M})(typeof self!='undefined'?self:this,function(){
'use strict';

// ---------- yardımcılar
const FOLD=s=>String(s||'').toLocaleLowerCase('tr').normalize('NFKD').replace(/[\u0300-\u036f]/g,'').replace(/ı/g,'i').replace(/[^\p{L}\p{N}]+/gu,' ').trim();
let _id=0;const uid=(p='id')=>p+'_'+Date.now().toString(36)+'_'+(++_id).toString(36)+'_'+Math.random().toString(36).slice(2,8);
const SECRET_RX=[/\b[a-z][a-z0-9+.-]*:\/\//i,/\b(user(?:name)?|pass(?:word)?|pwd|token|api_?key|auth)\s*[=:]/i,/\/(live|movie|series|timeshift)\/[^/\s]+\/[^/\s]+\//i];

// Mesajın içinde adres veya kimlik bilgisi var mı? Varsa gönderim reddedilir.
function findSecret(o,path='msg'){if(o==null)return null;if(typeof o=='string'){for(const r of SECRET_RX)if(r.test(o))return path;return null}
  if(typeof o!='object')return null;for(const k of Object.keys(o)){if(/^(u|url|src|stream|password|pass|user|username|token|xt|list|li)$/i.test(k)||/url|pass|token|cred/i.test(k))return path+'.'+k;const r=findSecret(o[k],path+'.'+k);if(r)return r}return null}

// ---------- ContentIdentity
// Katalog öğesinden yalnızca eşleştirme için gerekli, gizli olmayan alanlar alınır.
function identityOf(x){if(!x||!x.k)throw new Error('içerik yok');
  let title=String(x.meta&&x.meta.title||x.title||x.n||'').trim(),year=String(x.y||'').slice(0,4);
  const ym=/[\[(]?\b((?:19|20)\d\d)\b[\])]?\s*$/.exec(title);if(ym&&ym.index>1){if(!year)year=ym[1];title=title.slice(0,ym.index).trim()}
  // Kalite etiketi adın parçası değildir ("Film HD (2020)" ile "Film (2020)" aynı içerik)
  for(let i=0;i<3;i++){const t=title.replace(/\s*[\[(]?\b(4K|UHD|FHD|HD|SD|HEVC|H265|1080P|720P|MULTI ?SUB|DUAL)\b[\])]?\s*$/i,'').trim();if(t==title||!t)break;title=t}
  const id={v:1,kind:x.k,title:title.slice(0,120),year:/^\d{4}$/.test(year)?year:''};
  if(x.k=='live'&&x.id)id.tvgId=String(x.id).slice(0,80);
  if(x.meta){id.season=+x.meta.season||0;id.episode=+x.meta.ep||0}
  if(x.dur>0)id.dur=Math.round(x.dur/60);// dakika; yalnızca yardımcı ipucu
  return id}
// İki kimliğin eşleşme düzeyi: exact (kesin) / likely (büyük olasılıkla) / uncertain (kullanıcı onayı gerekir) / none
function similarity(a,b){a=FOLD(a);b=FOLD(b);if(!a||!b)return 0;if(a==b||a.replace(/ /g,'')==b.replace(/ /g,''))return 1;const A=new Set(a.split(' ')),B=new Set(b.split(' '));let i=0;A.forEach(w=>{if(B.has(w))i++});return i/Math.max(A.size,B.size)}
function matchIdentity(a,b){if(!a||!b||a.kind!=b.kind)return{level:'none',score:0};
  if(a.kind=='live'){if(a.tvgId&&b.tvgId&&a.tvgId.toLowerCase()==b.tvgId.toLowerCase())return{level:'exact',score:1};// kod farklıysa ada bakılır: yayıncılar aynı kanala farklı kod verebiliyor
    const s=similarity(a.title,b.title);return s==1?{level:'likely',score:.9}:s>=.6?{level:'uncertain',score:s}:{level:'none',score:s}}
  if(a.kind=='series'||a.season||b.season){if((a.season||0)!=(b.season||0)||(a.episode||0)!=(b.episode||0))return{level:'none',score:0}}
  const s=similarity(a.title,b.title);if(s<.6)return{level:'none',score:s};
  const yb=a.year&&b.year;if(yb&&a.year!=b.year)return{level:'none',score:0};
  if(s==1&&yb)return{level:'exact',score:1};if(s==1)return{level:'likely',score:.9};return{level:'uncertain',score:s}}
// Yerel katalogda en iyi eşleşme; belirsizse otomatik seçilmez
function resolveLocal(identity,catalog){let best=null;for(const x of catalog||[]){let id;try{id=identityOf(x)}catch(e){continue}const m=matchIdentity(identity,id);if(m.level=='none')continue;if(!best||m.score>best.match.score)best={item:x,match:m}}
  if(!best)return{status:'missing'};
  // Yıl bilinmiyorken aynı adlı, farklı yıllı içerikler varsa tahmin edilmez, sorulur
  if(best.match.level=='likely'&&identity.kind=='movie'&&!identity.year){const Y=new Set();for(const x of catalog){const id=identityOf(x);if(id.year&&matchIdentity(identity,id).level=='likely')Y.add(id.year)}if(Y.size>1)return{status:'confirm',item:best.item,match:best.match}}return{status:best.match.level=='exact'||best.match.level=='likely'?'ok':'confirm',item:best.item,match:best.match}}

// ---------- Oda modeli
const STATES=['playing','paused','buffering','idle'];
function createRoom(hostId,now=Date.now()){return{v:1,roomId:uid('room'),hostId,participants:[{id:hostId,joinedAt:now,lastSeen:now}],currentContent:null,playbackPosition:0,playbackState:'idle',seq:0,updatedAt:now,createdAt:now}}
function validateRoom(r){const e=[];if(!r||typeof r!='object')return['oda yok'];
  if(r.v!==1)e.push('sürüm');if(typeof r.roomId!='string'||!/^room_[\w]+$/.test(r.roomId))e.push('roomId');if(typeof r.hostId!='string'||!r.hostId)e.push('hostId');
  if(!Array.isArray(r.participants)||!r.participants.some(p=>p&&p.id==r.hostId))e.push('participants');if(r.participants&&r.participants.length>50)e.push('katılımcı sınırı');
  if(!(typeof r.playbackPosition=='number'&&r.playbackPosition>=0&&isFinite(r.playbackPosition)))e.push('playbackPosition');if(!STATES.includes(r.playbackState))e.push('playbackState');
  if(!Number.isInteger(r.seq)||r.seq<0)e.push('seq');if(!(r.createdAt>0)||!(r.updatedAt>=r.createdAt))e.push('zaman');
  if(r.currentContent!=null&&(typeof r.currentContent!='object'||!r.currentContent.kind||!r.currentContent.title))e.push('currentContent');
  if(findSecret(r))e.push('gizli bilgi');return e}

// ---------- Olaylar
const HOST_ONLY=new Set(['load','play','pause','seek','state']);
function makeEvent(type,room,senderId,payload={},now=Date.now()){return{type,roomId:room.roomId,senderId,eventId:uid('ev'),seq:HOST_ONLY.has(type)?++room.seq:0,ts:now,payload}}

// ---------- Saat farkı (NTP benzeri) ve kayma düzeltme
// t0: istek gönderildi (yerel), t1: karşıda alındı, t2: karşıdan yanıt gönderildi, t3: yanıt alındı (yerel)
function clockSample(t0,t1,t2,t3){return{offset:((t1-t0)+(t2-t3))/2,rtt:(t3-t0)-(t2-t1)}}
// En düşük gecikmeli örneklerin ortancası: ağdaki tek tük gecikmeleri yok sayar
function clockEstimate(samples){if(!samples.length)return{offset:0,rtt:0};const s=samples.slice().sort((a,b)=>a.rtt-b.rtt).slice(0,Math.max(1,Math.ceil(samples.length/2)));const o=s.map(x=>x.offset).sort((a,b)=>a-b);return{offset:o[Math.floor(o.length/2)],rtt:s[0].rtt}}
const SYNC={tolerance:.25,softMax:3,gain:.25,minRate:.92,maxRate:1.08,cooldown:6000};
// Ev sahibinin durumuna göre beklenen konum (sn). hostTs ev sahibinin saatinde, offset = ev sahibi saati − yerel saat
function expectedPosition(st,localNow,offset){const hostNow=localNow+offset;return st.playbackState=='playing'?st.playbackPosition+Math.max(0,hostNow-st.updatedAt)/1000:st.playbackPosition}
function syncAction(st,local,localNow,offset,cfg=SYNC){const exp=expectedPosition(st,localNow,offset),drift=local.position-exp,ad=Math.abs(drift);const a={drift,expected:exp};
  if(st.playbackState!='playing'){a.play=false;a.rate=1;if(ad>cfg.tolerance)a.seek=exp;return a}
  a.play=true;if(ad<=cfg.tolerance){a.rate=1;return a}
  if(ad<=cfg.softMax){// geride kaldıysa hızlan, öndeyse yavaşla; hız kaymayla orantılı ve sınırlı
    const r=1-drift*cfg.gain;a.rate=Math.min(cfg.maxRate,Math.max(cfg.minRate,+r.toFixed(3)));return a}
  a.rate=1;a.seek=exp;return a}

// ---------- Aktarım arayüzü ve sahte aktarım
// SyncTransport: { send(msg), onMessage(cb), close() }
class SyncTransport{constructor(){this._h=[]}onMessage(cb){this._h.push(cb)}_emit(m){this._h.forEach(h=>{try{h(m)}catch(e){}})}send(){throw new Error('uygulanmadı')}close(){}}
// Gecikme, titreme, kayıp, çift gönderim ve sıra bozulması üretebilen deterministik sahte ağ
function rng(seed){let s=seed>>>0||1;return()=>{s^=s<<13;s>>>=0;s^=s>>>17;s^=s<<5;s>>>=0;return s/4294967296}}
class MockHub{constructor(o={}){this.o=Object.assign({latency:40,jitter:0,drop:0,dup:0,seed:7},o);this.r=rng(this.o.seed);this.peers=new Set();this.q=[];this.now=0;this.sent=[]}
  connect(){const t=new MockTransport(this);this.peers.add(t);return t}
  deliver(from,msg){this.sent.push(JSON.parse(JSON.stringify(msg)));const s=JSON.stringify(msg);
    for(const p of this.peers){if(p===from||p.closed)continue;if(this.r()<this.o.drop)continue;const n=this.r()<this.o.dup?2:1;
      for(let i=0;i<n;i++)this.q.push({at:this.now+this.o.latency+this.r()*this.o.jitter+i,to:p,s})}}
  // Sanal zamanı ilerletir ve zamanı gelen mesajları teslim eder
  advance(ms){const end=this.now+ms;for(;;){this.q.sort((a,b)=>a.at-b.at);const m=this.q[0];if(!m||m.at>end)break;this.q.shift();this.now=m.at;m.to._emit(JSON.parse(m.s))}this.now=end}}
class MockTransport extends SyncTransport{constructor(hub){super();this.hub=hub;this.closed=false}send(msg){if(this.closed)throw new Error('kapalı');this.hub.deliver(this,msg)}close(){this.closed=true;this.hub.peers.delete(this)}}

// Gerçek aktarım: party/worker.js sunucusuna WebSocket. Kopunca artan aralıkla yeniden bağlanır; kesin ret kodlarında durur.
const FINAL={4001:'hello',4003:'anahtar',4004:'yok',4008:'dolu',4009:'yeni',4029:'hiz',1007:'json',1009:'boyut'};
class WSTransport extends SyncTransport{constructor({url,code,key='',name='',av='',onCtl=()=>{},onStatus=()=>{},WS=typeof WebSocket!='undefined'?WebSocket:null}){super();Object.assign(this,{url:url.replace(/^http/,'ws').replace(/\/+$/,''),code,key,name,av,onCtl,onStatus,WS,closed:false,n:0,up:false});this._open()}
  _open(){if(this.closed)return;this.onStatus('baglaniyor');const w=this.w=new this.WS(this.url+'/room/'+this.code);let beat=null,son=0;
    w.onopen=()=>{son=Date.now();w.send(JSON.stringify({t:'hello',key:this.key||undefined,name:this.name,av:this.av||undefined,cr:this.cr||undefined}));beat=setInterval(()=>{if(Date.now()-son>65000){w.onclose({code:1006});try{w.close()}catch(e){}return}try{w.send('p')}catch(e){}},25000)};
    w.onmessage=e=>{son=Date.now();if(w!==this.w||e.data=='q')return;let m;try{m=JSON.parse(e.data)}catch(x){return}if(m.t){if(m.t=='welcome'){this.n=0;this.up=true;this.onStatus('bagli')}this.onCtl(m)}else this._emit(m)};
    w.onclose=e=>{clearInterval(beat);if(w!==this.w)return;this.w=null;this.up=false;if(this.closed)return;if(FINAL[e.code]){this.closed=true;this.onStatus('kapandi',FINAL[e.code]);return}
      this.onStatus('koptu');this.tm=setTimeout(()=>this._open(),Math.min(15000,1000*Math.pow(2,this.n++))+Math.random()*500)}}
  // Görüşme kurulum mesajı (cal/rtc/ice)
  ham(m){if(!this.up||!this.w||this.w.readyState!=1)return false;this.w.send(JSON.stringify(m));return true}
  send(m){if(this.up&&this.w&&this.w.readyState==1)this.w.send(JSON.stringify(m))}
  // Sohbet (emoji/hazır mesaj/yazı). false: gönderilmedi (bağlı değil ya da bağlantı/hesap bilgisi içeriyor)
  say(k,v){if(!this.up||!this.w||this.w.readyState!=1||findSecret({x:v}))return false;this.w.send(JSON.stringify({t:'say',k,v}));return true}
  close(){this.closed=true;clearTimeout(this.tm);const w=this.w;this.w=null;if(w)try{w.close(1000)}catch(e){}}}
// Oda kurar: {code,key}. key yalnızca ev sahibinin cihazında, oturum boyunca tutulur.
async function createRemoteRoom(url,f=fetch){const r=await f(url.replace(/\/+$/,'')+'/room',{method:'POST'});if(!r.ok)throw new Error(r.status==429?'rate':'HTTP '+r.status);const j=await r.json();if(!/^[A-Z2-9]{8}$/.test(j.code)||!j.key)throw new Error('yanıt');return j}
const normCode=s=>String(s||'').toUpperCase().replace(/[^A-Z0-9]/g,'');

// Altyazı kimliği: yalnızca bilinen üç kaynak ve o kaynağın dosya numarası (adres taşınmaz, indirme adresini alıcı kendi kurar)
const SUBID={Gestdown:/^[\w-]{10,40}$/,OpenSubtitles:/^\d{1,12}$/,SubDL:/^[\w-]{1,60}\.zip$/};
function subRef(p){if(!p||typeof p!='object'||!Object.prototype.hasOwnProperty.call(SUBID,p.s)||typeof p.id!='string'||!SUBID[p.s].test(p.id)||!/^[a-z]{2,3}$/.test(p.l))return null;const o=+p.o||0;return{s:p.s,id:p.id,l:p.l,o:Math.max(-600,Math.min(600,Math.round(o*10)/10))}}
// ---------- Oynatıcı bağdaştırıcısı
// Gerçek <video> için; testte aynı arayüze sahip sahte oynatıcı kullanılır.
function videoAdapter(v){return{position:()=>v.currentTime||0,paused:()=>v.paused,play:()=>{const p=v.play();if(p&&p.catch)p.catch(()=>{})},pause:()=>v.pause(),seek:t=>{v.currentTime=Math.max(0,t)},rate:r=>{v.playbackRate=r},getRate:()=>v.playbackRate||1}}

// ---------- Akıllı Takip (ev sahibi açar): takılan konuk beklenir, tamponu dolunca herkes onun kaldığı saniyeden sürer
// sabir: bu kadar süren takılma bildirilir, max: en uzun bekleme, geri: en fazla bu kadar saniye geri dönülür, hak: 'pencere' içinde bir kişi en çok bu kadar bekletebilir, sarma: sarmadan hemen sonraki takılma hakkı yemez
const TAKIP={sabir:3000,max:30000,geri:20,hak:3,pencere:6e5,sarma:12000};
// ---------- WatchPartyManager
// Ev sahibi oynatmayı yönetir (oynat/duraklat/atla/içerik). Konuklar yalnızca uygular; konuktan gelen kontrol olayları yok sayılır.
class WatchPartyManager{
  constructor({transport,userId,player,clock=()=>Date.now(),catalog=()=>[],onEvent=()=>{}}){Object.assign(this,{transport,userId,player,clock,catalog,onEvent});this.room=null;this.seen=new Map();this.lastSeq=0;this.samples=[];this.offset=0;this.pending=null;this.bek=new Map();this.pas=new Set();this.hak=new Map();this.bekT=0;this.sonSar=-1e9;this.stats={dup:0,stale:0,rejected:0,blocked:0};
    transport.onMessage(m=>this._recv(m))}
  get isHost(){return!!this.room&&this.room.hostId==this.userId}
  _send(type,payload){const ev=makeEvent(type,this.room,this.userId,payload,this.clock());const bad=findSecret(ev);if(bad){this.stats.blocked++;throw new Error('gizli bilgi içeren mesaj gönderilmedi: '+bad)}this.transport.send(ev);return ev}
  create(){this.room=createRoom(this.userId,this.clock());this.lastSeq=0;return this.room}
  join(roomId){this.room={v:1,roomId,hostId:null,participants:[],currentContent:null,playbackPosition:0,playbackState:'idle',seq:0,updatedAt:this.clock(),createdAt:this.clock()};this._send('join',{});this.ping()}
  // Sunucu kimliği verdi (ilk bağlantı ya da yeniden bağlanma)
  attach({id,host,hostId,code}){this.userId=id;this.samples=[];
    if(host){if(!this.room){this.create();this.room.roomId='room_'+code}Object.assign(this.room,{hostId:id,participants:[{id,joinedAt:this.clock(),lastSeen:this.clock()}]});this.heartbeat()}
    else if(hostId)this.join('room_'+code);else{const r=this.room;this._temiz();this.join('room_'+code);if(r)this.room.currentContent=r.currentContent}}
  // Ev sahibi değişti ya da yeniden bağlandı: durum yeni kimlikten yeniden istenir
  hostChanged(id){if(this.isHost||!this.room||this.room.hostId==id)return;this.room.hostId=null;this.lastSeq=0;this.samples=[];if(id){this._send('join',{});this.ping()}}
  buffering(){this._need();if(this.bekT||this.room.playbackState!='playing')return;this.room.playbackState='buffering';this.heartbeat()}
  leave(){if(this.room)this._send('leave',{});this.room=null}
  // --- ev sahibi kontrolleri
  _need(){if(!this.isHost)throw new Error('yalnızca ev sahibi kontrol eder')}
  load(item){this._need();const id=identityOf(item);this._temiz();Object.assign(this.room,{currentContent:id,playbackPosition:0,playbackState:'paused',updatedAt:this.clock()});this._send('load',{content:id})}
  play(){this._need();this._birak();this._state('playing')}
  pause(){this._need();if(this.bekT)return;this._state('paused')}
  seek(t){this._need();if(!this.bekT)this.sonSar=this.clock();Object.assign(this.room,{playbackPosition:Math.max(0,+t||0),updatedAt:this.clock()});this._send('seek',{pos:this.room.playbackPosition,state:this.room.playbackState,at:this.room.updatedAt})}
  _state(s){Object.assign(this.room,{playbackPosition:this.player.position(),playbackState:s,updatedAt:this.clock()});this._send(s=='playing'?'play':'pause',{pos:this.room.playbackPosition,at:this.room.updatedAt})}
  heartbeat(){if(this.isHost&&this.room.currentContent){this.room.playbackPosition=this.player.position();this.room.updatedAt=this.clock();this._send('state',{pos:this.room.playbackPosition,state:this.room.playbackState,at:this.room.updatedAt,content:this.room.currentContent,...(this.room.sf?{sf:1,bk:[...this.bek.keys()]}:{})})}}
  // --- Akıllı Takip, ev sahibi
  takip(on){this._need();this.room.sf=!!on;if(!on){this.hak.clear();this.pas.clear();if(this.bekT)return this.devam('kapali')}this.heartbeat()}
  _temiz(){this.bek.clear();this.pas.clear();this.bekT=0;if(this.room)this.room.bk=[]}
  _birak(){if(this.bekT){for(const id of this.bek.keys())this.pas.add(id);this.bek.clear();this.bekT=0}}
  // Beklemeyi bitir: hala takılı olanlar hazır diyene kadar yeniden bekletemez
  devam(neden){if(!this.bekT)return;this._birak();this.player.play();this._state('playing');this.heartbeat();this.onEvent({type:'follow-end',why:neden||'elle'})}
  // Saniyede bir: odadan çıkan beklenmez, süre dolunca sürdürülür
  bekle(ids){if(ids){for(const k of[this.bek,this.pas,this.hak])for(const id of[...k.keys()])if(!ids.includes(id))k.delete(id)}if(!this.bekT)return;if(!this.bek.size)return this.devam('hazir');if(this.clock()-this.bekT>=TAKIP.max)this.devam('sure')}
  _buf(m){const id=m.senderId,p=m.payload||{},now=this.clock();if(!this.room.sf||!this.room.currentContent||this.room.currentContent.kind=='live')return;
    if(!p.s){this.pas.delete(id);if(this.bek.delete(id)&&this.bekT){if(this.bek.size){this.heartbeat();this.onEvent({type:'follow',ids:[...this.bek.keys()]})}else this.devam('hazir')}return}
    if(this.bek.has(id)||this.pas.has(id)||!this.bekT&&this.room.playbackState!='playing')return;
    const H=(this.hak.get(id)||[]).filter(t=>now-t<TAKIP.pencere);this.hak.set(id,H);if(H.length>=TAKIP.hak)return;if(now-this.sonSar>TAKIP.sarma)H.push(now);
    this.bek.set(id,now);if(!this.bekT){this.bekT=now;this.room.playbackState='buffering';this.player.pause()}
    const ben=this.player.position(),o=+p.pos;if(isFinite(o)&&o>=0&&ben-o>.3&&ben-o<=TAKIP.geri)this.player.seek(o);
    this.heartbeat();this.onEvent({type:'follow',ids:[...this.bek.keys()]})}
  // --- Akıllı Takip, konuk. takili: takılma sürerken eşitleme ileri atlatmasın
  takildi(){if(this.isHost||!this.room||!this.room.sf||!this.room.hostId)return false;this._send('buf',{s:1,pos:this.player.position()});return true}
  hazir(){this.takili=false;if(!this.isHost&&this.room&&this.room.hostId)this._send('buf',{s:0})}
  ping(){this._send('ping',{t0:this.clock()})}
  // --- konuk: belirsiz içerik eşleşmesinde kullanıcı onayı
  // Kişi, adı tutmayan içeriği kendi listesinden seçti
  choose(item){if(!this.room||!this.room.currentContent)return;this._cn=(this._cn||0)+1;this.pending=null;this.local=item;this.onEvent({type:'content',item,confirmed:true})}
  confirmContent(yes){const p=this.pending;this.pending=null;if(!p)return;if(yes){this.local=p.item;this.onEvent({type:'content',item:p.item,confirmed:true})}else this.onEvent({type:'content-declined'})}
  _recv(m){if(!m||!this.room||m.roomId!=this.room.roomId||m.senderId==this.userId)return;
    if(this.seen.has(m.eventId)){this.stats.dup++;return}this.seen.set(m.eventId,1);if(this.seen.size>500)this.seen.delete(this.seen.keys().next().value);
    if(findSecret(m)){this.stats.rejected++;return}
    const now=this.clock();
    if(m.type=='ping'){if(this.isHost)this._send('pong',{t0:m.payload.t0,t1:now,t2:this.clock(),to:m.senderId});return}
    if(m.type=='pong'){if(m.payload.to!=this.userId)return;this.samples.push(clockSample(m.payload.t0,m.payload.t1,m.payload.t2,now));if(this.samples.length>9)this.samples.shift();this.offset=clockEstimate(this.samples).offset;if(this.samples.length<4)this.ping();else if(this.samples.length==4)this.apply();return}
    if(m.type=='join'){if(this.isHost){if(!this.room.participants.some(p=>p.id==m.senderId)){if(this.room.participants.length>=50)return;this.room.participants.push({id:m.senderId,joinedAt:now,lastSeen:now})}this._send('room',{to:m.senderId,room:Object.assign({},this.room,{participants:this.room.participants.map(p=>({id:p.id}))})})}return}
    if(m.type=='leave'){if(this.isHost)this.room.participants=this.room.participants.filter(p=>p.id!=m.senderId);return}
    if(m.type=='room'){if(this.isHost||this.room.hostId)return;const r=m.payload.room;if(validateRoom(Object.assign({},r,{participants:r.participants||[]})).filter(e=>e!='zaman').length)return;this.room.hostId=r.hostId;if(m.senderId!=r.hostId){this.room.hostId=null;return}
      this.lastSeq=r.seq;Object.assign(this.room,{currentContent:r.currentContent,playbackPosition:r.playbackPosition,playbackState:r.playbackState,updatedAt:r.updatedAt,seq:r.seq,sf:!!r.sf,bk:[]});if(r.currentContent)this._content(r.currentContent);this.apply();return}
    // Ev sahibinin internetten açtığı altyazının kaynağı ve numarası; kişi isterse kendi cihazına kaynağından indirir
    if(m.type=='sub'){if(m.senderId==this.room.hostId&&!this.isHost){const s=subRef(m.payload);if(s)this.onEvent({type:'sub',sub:s})}return}
    if(m.type=='buf'){if(this.isHost)this._buf(m);return}
    if(HOST_ONLY.has(m.type)){
      if(!this.room.hostId||m.senderId!=this.room.hostId){this.stats.rejected++;return}// yalnızca ev sahibi
      if(m.seq<=this.lastSeq){this.stats.stale++;return}// eski veya sırası bozulmuş
      this.lastSeq=m.seq;const p=m.payload||{};
      if(m.type=='load'){Object.assign(this.room,{currentContent:p.content,playbackPosition:0,playbackState:'paused',updatedAt:m.ts});this._content(p.content);return}
      if(m.type=='state'&&p.content&&JSON.stringify(p.content)!==JSON.stringify(this.room.currentContent)){this.room.currentContent=p.content;this._content(p.content)}
      Object.assign(this.room,{playbackPosition:+p.pos||0,updatedAt:+p.at||m.ts,playbackState:m.type=='play'?'playing':m.type=='pause'?'paused':(STATES.includes(p.state)?p.state:this.room.playbackState)});
      if(m.type=='state'){this.room.sf=!!p.sf;this.room.bk=Array.isArray(p.bk)?p.bk.filter(x=>typeof x=='string').slice(0,8):[];this.onEvent({type:'follow',ids:this.room.bk})}else if(m.type=='play'&&this.room.bk&&this.room.bk.length){this.room.bk=[];this.onEvent({type:'follow',ids:[]})}this.apply()}}
  _content(id){const n=this._cn=(this._cn||0)+1;this.local=null;this.pending=null;const c=this.catalog(id);if(c&&c.then)c.then(a=>{if(n==this._cn&&this.room)this._found(id,a)},()=>{if(n==this._cn)this._found(id,[])});else this._found(id,c)}
  _found(id,cat){const r=resolveLocal(id,cat);
    if(r.status=='ok'){this.local=r.item;this.onEvent({type:'content',item:r.item,confirmed:false})}
    else if(r.status=='confirm'){this.pending=r;this.onEvent({type:'confirm-needed',identity:id,candidate:identityOf(r.item),score:r.match.score})}
    else this.onEvent({type:'content-missing',identity:id})}
  // Konukta: ev sahibinin durumuna yaklaş
  apply(){if(this.isHost||!this.room||!this.room.currentContent||!this.local||!this.room.hostId)return null;
    // Canlı yayında sağlayıcıların gecikmesi farklıdır, ortak zaman çizgisi yoktur: yalnızca kanal eşlenir
    if(this.room.currentContent.kind=='live')return{live:true};
    // Saat farkı ölçülmeden oynarken konum düzeltilmez: yanlış saat birkaç saniyelik hatalı atlama yaptırır
    if(!this.samples.length&&this.room.playbackState=='playing'){if(this.player.paused())this.player.play();return{wait:true}}
    if(this.takili&&this.room.sf&&this.room.playbackState=='playing')return{takili:true};
    const now=this.clock(),a=syncAction(this.room,{position:this.player.position()},now,this.offset,this.corr?Object.assign({},SYNC,{tolerance:.1}):SYNC);
    // Oynarken art arda atlama yok: yavaş cihaz atladıktan sonra tamponunu doldurabilsin
    if(a.seek!=null&&a.play){if(this.lastSeek!=null&&now-this.lastSeek<SYNC.cooldown){a.held=true;delete a.seek}else this.lastSeek=now}
    this.corr=a.rate!=1;if(a.seek!=null)this.player.seek(a.seek);this.player.rate(a.rate);if(a.play&&this.player.paused())this.player.play();else if(!a.play&&!this.player.paused())this.player.pause();return a}}

return{identityOf,matchIdentity,resolveLocal,similarity,createRoom,validateRoom,makeEvent,findSecret,clockSample,clockEstimate,expectedPosition,syncAction,SYNC,TAKIP,SyncTransport,MockHub,MockTransport,WSTransport,createRemoteRoom,normCode,subRef,videoAdapter,WatchPartyManager,HOST_ONLY};
});
