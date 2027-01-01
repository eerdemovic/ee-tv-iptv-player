// Otagora — Birlikte izlemede sesli/görüntülü görüşme (WebRTC). Yalnızca kişi "katıl" deyince mikrofon/kamera açılır.
// Ses ve görüntü cihazlar arasında doğrudan ve şifreli gider; oda sunucusu yalnızca bağlantı kurulum mesajını iletir (party/worker.js: cal, rtc, ice).
(function(){'use strict';
const STUN=[{urls:'stun:stun.cloudflare.com:3478'}],no=id=>+String(id).slice(1)||0,bek=ms=>new Promise(r=>setTimeout(r,ms));
// o: send(mesaj) → gönderildi mi, tv: görüntü alınmaz/verilmez, ciz(): durum değişti, uyar(kod)
window.EECall=function(o){let me='',list=[],K=0,sus=false,ses=null,kam=null,ice=null,iceB=null,ist=false;const P=new Map();
  const bildir=()=>o.send({t:'cal',v:K,m:sus}),durdur=s=>s&&s.getTracks().forEach(t=>{t.onended=null;t.stop()});
  async function medya(v){if(!navigator.mediaDevices||!navigator.mediaDevices.getUserMedia)throw new Error('yok');
    try{return await navigator.mediaDevices.getUserMedia(v?{video:{width:{ideal:320},height:{ideal:240},frameRate:{ideal:15,max:20},facingMode:'user'}}:{audio:{echoCancellation:true,noiseSuppression:true,autoGainControl:true}})}
    catch(e){throw new Error(/NotAllowed|Security|Permission/.test(e.name)?'izin':/NotFound|Overconstrained/.test(e.name)?'yok':'mesgul')}}
  // Bazı televizyonlar mikrofonu uygulamaya vermez, yalnızca tam sessizlik döner: anlaşılırsa kişi uyarılır
  async function sessizMi(s){const C=window.AudioContext||window.webkitAudioContext;if(!C)return false;const c=new C();try{if(c.state!='running')await Promise.race([c.resume(),bek(800)]);if(c.state!='running')return false;const a=c.createAnalyser(),b=new Float32Array(a.fftSize);c.createMediaStreamSource(s).connect(a);for(let i=0;i<50;i++){await bek(100);a.getFloatTimeDomainData(b);if(b.some(x=>x!==0)||ses!==s||sus)return false}return true}finally{c.close().catch(()=>{})}}
  function kapat(id){const e=P.get(id);if(!e)return;P.delete(id);clearTimeout(e.tm);e.pc.onconnectionstatechange=e.pc.ontrack=null;try{e.pc.close()}catch(x){}if(e.au){e.au.srcObject=null;e.au.remove()}}
  function kur(id,dene=0){const es=P.get(id);kapat(id);const pc=new RTCPeerConnection({iceServers:ice||STUN,bundlePolicy:'max-bundle'}),e={pc,id,dene,st:'baglaniyor',vi:null,au:null,tm:0};P.set(id,e);
    pc.ontrack=v=>{const s=new MediaStream([v.track]);if(v.track.kind=='video')e.vi=s;else{const a=e.au||(e.au=document.createElement('audio'));a.autoplay=true;a.className='ptAu';a.srcObject=s;if(!a.isConnected)document.body.append(a);const p=a.play();p&&p.catch(()=>{})}o.ciz()};
    pc.onconnectionstatechange=()=>{if(P.get(id)!==e)return;const s=pc.connectionState;clearTimeout(e.tm);if(s=='connected'){e.st='bagli';e.dene=0;hiz(e)}else if(s=='failed')yine(e);else if(s=='disconnected'){e.st='baglaniyor';e.tm=setTimeout(()=>yine(e),8000)}o.ciz()};
    e.tm=setTimeout(()=>{if(e.st!='bagli')yine(e)},15000);return e}
  // Kopan bağlantıyı yalnızca teklif eden taraf yeniden kurar; üçüncü denemeden sonra durulur
  function yine(e){if(P.get(e.id)!==e||!K)return;if(e.dene>=2){e.st='olmadi';o.ciz();return}e.st='baglaniyor';if(no(me)<no(e.id))teklif(e.id,e.dene+1);else{clearTimeout(e.tm);e.dene++;e.tm=setTimeout(()=>yine(e),15000)}o.ciz()}
  function hiz(e){const v=e.pc.getSenders().find(s=>s===e.vs);if(!v)return;try{const p=v.getParameters();if(p.encodings&&p.encodings[0]){p.encodings[0].maxBitrate=220000;v.setParameters(p).catch(()=>{})}}catch(x){}}
  async function bag(e){for(const t of e.pc.getTransceivers()){const v=t.receiver.track.kind=='video';if(v){e.vs=t.sender;t.direction=o.tv?'inactive':'sendrecv'}else{e.as=t.sender;t.direction='sendrecv'}const s=v?kam:ses;await t.sender.replaceTrack(s&&!(v&&o.tv)?s.getTracks()[0]:null)}}
  const topla=pc=>pc.iceGatheringState=='complete'?0:Promise.race([new Promise(r=>{pc.addEventListener('icegatheringstatechange',()=>{if(pc.iceGatheringState=='complete')r()})}),bek(2000)]);
  async function yolla(e,k){await topla(e.pc);if(P.get(e.id)===e)o.send({t:'rtc',to:e.id,k,v:e.pc.localDescription.sdp})}
  async function teklif(id,dene){const e=kur(id,dene);try{e.pc.addTransceiver('audio');e.pc.addTransceiver('video');await bag(e);await e.pc.setLocalDescription(await e.pc.createOffer());await yolla(e,'o')}catch(x){if(P.get(id)===e){e.st='olmadi';o.ciz()}}}
  async function gelen(m){if(!K||!list.some(p=>p.id==m.id))return;if(m.k=='o'){if(no(m.id)>=no(me))return;await(iceB||0);if(!K)return;const eski=P.get(m.id),e=kur(m.id,eski?eski.dene:0);try{await e.pc.setRemoteDescription({type:'offer',sdp:m.v});await bag(e);await e.pc.setLocalDescription(await e.pc.createAnswer());await yolla(e,'a')}catch(x){if(P.get(m.id)===e){e.st='olmadi';o.ciz()}}}
    else if(m.k=='a'){const e=P.get(m.id);if(e&&e.pc.signalingState=='have-local-offer')try{await e.pc.setRemoteDescription({type:'answer',sdp:m.v})}catch(x){yine(e)}}}
  function esle(){if(!K||!ist)return;const L=list.filter(p=>p.id!=me&&p.c);for(const id of[...P.keys()])if(!L.some(p=>p.id==id))kapat(id);for(const p of L)if(!P.has(p.id)&&no(me)<no(p.id))teklif(p.id,0)}
  function gir(){ist=false;let r;const b=iceB=new Promise(x=>{r=x});iceB.r=r;bildir();o.send({t:'ice'});return Promise.race([b,bek(3000)]).then(()=>{if(iceB!==b||!K)return;iceB=null;ist=true;esle()})}
  const A={
    get k(){return K},get sus(){return sus},get kam(){return kam},
    // Konuşuyor mu: gelen sesin anlık düzeyi
    konusan(id){const e=P.get(id);if(!e||e.st!='bagli')return false;try{const r=e.pc.getReceivers().find(x=>x.track&&x.track.kind=='audio'),s=r&&r.getSynchronizationSources()[0];return!!s&&s.audioLevel>.02&&performance.timeOrigin+performance.now()-s.timestamp<1500||!!s&&s.audioLevel>.02&&performance.now()-s.timestamp<1500}catch(x){return false}},
    durum:id=>{const e=P.get(id);return e?{st:e.st,vi:e.vi}:null},
    async katil(v){if(K||A.b)return;A.b=1;try{ses=await medya(false);if(v)try{kam=await medya(true)}catch(e){o.uyar('kam-'+e.message)}}catch(e){o.uyar('mik-'+e.message);return}finally{A.b=0}
      sus=false;K=kam?2:1;const s=ses;s.getTracks()[0].onended=()=>A.cik();if(kam)kam.getTracks()[0].onended=()=>A.kamera(false);sessizMi(s).then(x=>{if(x&&ses===s)o.uyar('sessiz')}).catch(()=>{});gir();o.ciz()},
    mikrofon(ac){if(!K)return;sus=!ac;ses.getTracks()[0].enabled=!sus;bildir();o.ciz()},
    async kamera(ac){if(!K||o.tv||A.b||ac==!!kam)return;if(ac){A.b=1;let s;try{s=await medya(true)}catch(e){return void o.uyar('kam-'+e.message)}finally{A.b=0}if(!K)return durdur(s);kam=s;s.getTracks()[0].onended=()=>A.kamera(false)}else{durdur(kam);kam=null}
      K=kam?2:1;for(const e of P.values())if(e.vs){e.vs.replaceTrack(kam?kam.getTracks()[0]:null).catch(()=>{});hiz(e)}bildir();o.ciz()},
    cik(sessiz){if(!K)return;K=0;ist=false;iceB=null;for(const id of[...P.keys()])kapat(id);durdur(ses);durdur(kam);ses=kam=null;sus=false;if(!sessiz)bildir();o.ciz()},
    // Oda bağlantısı (yeniden) kuruldu: kimlik değişir, görüşme yeniden kurulur
    ben(id,peers){me=id;list=peers;for(const x of[...P.keys()])kapat(x);if(K)gir()},
    kisiler(p){list=p;esle()},
    ctl(m){if(m.t=='rtc')gelen(m);else if(m.t=='ice'){ice=Array.isArray(m.s)&&m.s.length?m.s:null;iceB&&iceB.r()}else if(m.t=='red'&&m.type=='gorusme'){o.uyar('dolu');A.cik(true)}else if(m.t=='red'&&m.type=='kamera'){o.uyar('kameradolu');A.kamera(false)}},
    _P:P};
  return A};
})();
