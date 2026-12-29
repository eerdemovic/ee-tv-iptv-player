// EE TV — Birlikte izleme arayüzü. Yalnızca özellik açılınca yüklenir; index.html'deki genel işlevleri kullanır.
// Yayın kişinin kendi aboneliğinden oynar. Odaya yalnızca içeriğin adı/yılı/bölümü ve oynatma konumu gider.
(function(){'use strict';
const W=window.EEWatchParty,U=window.PARTY_URL;let T=null,M=null,st='',why='',code='',key='',me='',peers=[],host=false,wait='',ayri=false,busy=false,ours=0,tk=0,hb=0,bufT=0;
const D=document.createElement('dialog');D.id='pty';D.innerHTML='<div class="dh"><h3 style="flex:1">Birlikte izle</h3><button class="ghost" data-pt="x" aria-label="Kapat">✕</button></div><div id="ptB"></div>';
const css=document.createElement('style');css.textContent='#pty{width:min(480px,92vw)}#ptB>*{margin:0 0 12px}#ptB input{width:100%}#ptB .kod{font:700 34px/1.2 ui-monospace,monospace;letter-spacing:3px;text-align:center;padding:14px;border-radius:14px;background:var(--p2);color:var(--t);-webkit-user-select:text;user-select:text}#ptB ul{list-style:none;padding:0}#ptB li{padding:8px 2px;border-bottom:1px solid var(--b)}#ptB li small{color:var(--m)}#ptB .hat{color:var(--err)}#ptB .iki{display:flex;flex-wrap:wrap}#ptB .iki>*{margin:0 8px 8px 0}#ptR{position:absolute;top:18px;right:18px;z-index:6;background:rgba(var(--bgr),.8);color:var(--t);border:1px solid var(--b);border-radius:999px;padding:6px 14px;font-size:14px;font-weight:600;pointer-events:none;transition:opacity .3s}#main.idle #ptR{opacity:0}';
document.head.append(css);document.body.append(D);const R=document.createElement('div');R.id='ptR';R.hidden=true;$('#stage').append(R);
const NED={yok:'Bu oda bulunamadı ya da süresi doldu. Kodu kontrol et.',dolu:'Oda dolu (en fazla 8 kişi).',yeni:'Oda başka bir cihazdan açıldı.',hiz:'Çok fazla istek gönderildi, biraz sonra tekrar dene.'};
const V0=()=>A().v,vid=()=>({position:()=>V0().currentTime||0,paused:()=>V0().paused,play:()=>{ours=Date.now();const p=V0().play();p&&p.catch&&p.catch(()=>{})},pause:()=>{ours=Date.now();V0().pause()},seek:t=>{ours=Date.now();V0().currentTime=Math.max(0,t)},rate:r=>{if(V0().playbackRate!=r)V0().playbackRate=r},getRate:()=>V0().playbackRate||1});
const sade=x=>({k:x.k,n:x.meta?x.n:dn(x),y:yr(x),id:x.id,meta:x.meta});
// Kendi katalogundan aday bul; Xtream dizilerinde bölümler sağlayıcıdan istenir
async function aday(id){const w=FOLD(id.title).split(/\s+/).filter(Boolean)[0]||'',L=ITEMS.filter(x=>x.k==id.kind&&!x.hid&&!ADULT.test(x.g)&&(id.kind=='live'&&id.tvgId&&x.id==id.tvgId||(x._f||(x._f=FOLD(dn(x)))).includes(w)));
  if(id.kind!='series'||!id.episode)return L.map(x=>Object.assign(sade(x),{_x:x}));
  const S0=L.map(x=>({x,m:W.matchIdentity({kind:'movie',title:id.title},{kind:'movie',title:dn(x)})})).filter(z=>z.m.level!='none').sort((a,b)=>b.m.score-a.m.score).slice(0,3),o=[];
  for(const{x}of S0){let E=x.eps;if(!E){const j=await fetchInfo(x),l=S.lists.find(z=>z.id==x.li);E=j&&j.episodes&&l&&l.xt?(j.episodes[id.season]||[]).map(p=>epItem(x,p,id.season,l.xt)):[]}
    for(const e of E)if(e.meta&&e.meta.season==id.season&&e.meta.ep==id.episode)o.push({k:'series',n:e.meta.title,meta:e.meta,_x:e})}
  return o}
function olay(e){if(e.type=='content'){wait='';ayri=false;busy=true;const x=e.item._x;rows=x.c?x.c.items:[x];if(x.k=='series'&&x.meta&&!x.c)keepEp(x);try{if(!cur||cur.key!=x.key)play(x)}finally{busy=false}if(D.open)D.close();toast('Birlikte: '+(x.meta?x.n:dn(x)),2500)}
  else if(e.type=='confirm-needed'){wait='onay';ac()}else if(e.type=='content-missing'){wait='eksik';toast('Odadaki içerik senin listende bulunamadı',5000)}else if(e.type=='content-declined')wait='eksik';ciz()}
function ctl(m){if(m.t=='welcome'){host=m.host;peers=m.peers;if(!M)M=new W.WatchPartyManager({transport:T,userId:m.id,player:vid(),catalog:aday,onEvent:olay});M.attach({id:m.id,host,hostId:m.hostId,code});
    if(host&&cur&&!M.room.currentContent)yukle(cur);clearInterval(tk);clearInterval(hb);tk=setInterval(tik,1000);hb=setInterval(()=>{if(!T||!T.up)return;try{if(host)M.heartbeat();else if(M.samples.length<5||Date.now()-(M._pg||0)>3e4){M._pg=Date.now();M.ping()}}catch(e){}},5000)}
  else if(m.t=='peers'){const a=peers.length;peers=m.peers;if(M&&!host)M.hostChanged((peers.find(p=>p.host)||{}).id||null);if(host&&peers.length>a)toast('Odaya biri katıldı · '+peers.length+' kişi',2500)}ciz()}
function tik(){if(!M||host||ayri||!M.local||!cur||V0().readyState<1||T&&!T.up)return;try{M.apply()}catch(e){}}
function yukle(c){if(ADULT.test(c.g)){M.room.currentContent=null;toast('Bu içerik odayla paylaşılmaz',3500);return}try{M.load(sade(c));if(!V0().paused&&V0().readyState>2)M.play()}catch(e){toast('Bu içerik odayla paylaşılamadı',3500)}}
function kur(){T=new W.WSTransport({url:U,code,key,name:me,onCtl:ctl,onStatus:(s,w)=>{st=s;why=w||'';if(s=='kapandi'){const n=NED[w]||'Bağlantı kapandı.';ayril(1);why=n;toast(n,5000)}ciz()}})}
function ayril(sessiz){clearInterval(tk);clearInterval(hb);clearTimeout(bufT);if(M&&!host)try{V0().playbackRate=1}catch(e){}if(T)T.close();T=M=null;st=code=key=wait='';peers=[];host=ayri=false;if(!sessiz){why='';toast('Odadan ayrıldın',2000)}ciz()}
const dis=c=>c.slice(0,4)+'-'+c.slice(4);
function ciz(){R.hidden=!M;if(M)R.textContent='👥 '+peers.length+(st!='bagli'?' · bağlanıyor…':ayri?' · odadan ayrı izliyorsun':'');if(!D.open)return;const B=$('#ptB'),f=document.activeElement&&document.activeElement.dataset?document.activeElement.dataset.pt:'',k=$('#ptK')?$('#ptK').value:'';let h='';
  if(!T){h=(why?'<p class="hat" role="alert">'+esc(why)+'</p>':'')+`<p class="note">Arkadaşlarınla aynı anda izle. Herkes kendi listesinden oynatır; oda yalnızca içeriğin adını ve oynatma konumunu paylaşır. Hesap bilgilerin ve liste adresin gönderilmez.</p><input id="ptN" maxlength="20" placeholder="Adın (isteğe bağlı)" value="${esc(me)}"><button class="on" data-pt="kur" style="width:100%">Oda kur</button><p class="note" style="text-align:center">ya da</p><input id="ptK" maxlength="12" placeholder="Oda kodu" autocomplete="off" autocapitalize="characters" spellcheck="false" value="${esc(k)}"><button data-pt="kat" style="width:100%">Odaya katıl</button>`}
  else{h=`<div class="kod" dir="ltr">${esc(dis(code))}</div><p class="note">${st!='bagli'?'Bağlanıyor…':host?'Bu kodu arkadaşlarına gönder. Oynatmayı sen yönetirsin.':!peers.some(p=>p.host)?'Ev sahibi şu an bağlı değil. Geri gelince devam edilecek.':'Oynatmayı ev sahibi yönetiyor.'}</p>`;
    if(wait=='onay'&&M.pending){const c=M.pending.item,q=M.room.currentContent;h+=`<p>Odada <b>${esc(q.title)}</b>${q.year?' ('+esc(q.year)+')':''} oynuyor. Listendeki en yakın içerik: <b>${esc(c.n)}</b>. Aynı içerik mi?</p><div class="iki"><button class="on" data-pt="evet">Evet, oynat</button><button data-pt="hayir">Hayır</button></div>`}
    else if(wait=='eksik'&&M.room.currentContent)h+=`<p class="hat">“${esc(M.room.currentContent.title)}” senin listende bulunamadı.</p>`;
    if(ayri)h+='<button class="on" data-pt="don" style="width:100%">Odadaki içeriğe dön</button>';
    if(M&&M.room&&M.room.currentContent&&M.room.currentContent.kind=='live')h+='<p class="note">Canlı yayında yalnızca kanal eşitlenir; sağlayıcılar arasında birkaç saniye fark olabilir.</p>';
    h+='<ul>'+peers.map((p,i)=>`<li>${esc(p.name||'İzleyici '+(i+1))} <small>${p.host?'· ev sahibi':''}${M&&p.id==M.userId?' · sen':''}</small></li>`).join('')+'</ul><div class="iki">'+(host&&!cur?'<button class="on" data-pt="x">İçerik seç</button>':'')+'<button data-pt="kop">Kodu kopyala</button><button data-pt="cik">Odadan ayrıl</button></div>'}
  B.innerHTML=h;const n=B.querySelector(`[data-pt="${f}"]`)||(TV&&B.querySelector('button.on,button'));if(n&&(f||TV))n.focus()}
function ac(){if(!D.open){D.showModal();ciz();if(TV)setTimeout(()=>{const b=D.querySelector('#ptB button.on,#ptB button');b&&b.focus()},60)}else ciz()}
async function katil(k){code=k;host=false;why='';kur();ciz()}
D.addEventListener('click',async e=>{if(e.target==D)return D.close();const b=e.target.closest('[data-pt]');if(!b)return;const a=b.dataset.pt;if(a=='x')return D.close();
  if(a=='kur'||a=='kat')me=$('#ptN').value.trim().slice(0,20);
  if(a=='kur'){b.disabled=true;try{const j=await W.createRemoteRoom(U);code=j.code;key=j.key;why='';kur()}catch(x){why=x.message=='rate'?NED.hiz:'Sunucuya ulaşılamadı. İnternet bağlantını kontrol et.'}ciz()}
  else if(a=='kat'){const k=W.normCode($('#ptK').value);if(k.length!=8){why='Oda kodu 8 karakter olmalı.';return ciz()}katil(k)}
  else if(a=='kop')toast(copyTxt(dis(code))?'Oda kodu kopyalandı':'Kopyalanamadı',2000);else if(a=='cik')ayril();
  else if(a=='evet'){M.confirmContent(true)}else if(a=='hayir'){M.confirmContent(false)}
  else if(a=='don'){ayri=false;M._content(M.room.currentContent);ciz()}});
D.addEventListener('keydown',e=>{if(e.key=='Enter'&&e.target.id=='ptK'){e.preventDefault();D.querySelector('[data-pt="kat"]').click()}});
// Oynatıcı olayları: ev sahibininki odaya gider; konuğunki geri alınır
slots.forEach(s=>{const v=s.v,is=()=>M&&s==A()&&cur&&T&&T.up,ev=()=>host&&M.room.currentContent&&cur.k!='live';
  v.addEventListener('playing',()=>{clearTimeout(bufT);if(is()&&ev())M.play()});v.addEventListener('seeked',()=>{if(is()&&ev())M.seek(v.currentTime)});
  v.addEventListener('pause',()=>{if(!is()||v.ended&&!host)return;if(ev()){if(v.readyState>1)M.pause()}else if(!host&&!ayri&&M.local&&cur.k!='live'&&M.room.playbackState=='playing'&&Date.now()-ours>800&&v.readyState>2)toast('Oynatmayı ev sahibi yönetiyor. Kendin yönetmek için odadan ayrıl.',3000)});
  v.addEventListener('waiting',()=>{if(!is()||!ev())return;clearTimeout(bufT);bufT=setTimeout(()=>{if(is()&&ev()&&!v.paused&&v.readyState<3)M.buffering()},700)})});
window.PTY={ac,play(c){if(!M||busy)return;if(host){const i=M.room.currentContent;if(PTY._k!=c.key||!i){PTY._k=c.key;yukle(c)}}else if(M.local&&M.local._x&&M.local._x.key!=c.key){ayri=true;M.local=null;toast('Odadan ayrı izliyorsun. Dönmek için: Ayarlar → Birlikte izle',4000);ciz()}},_d:()=>({M,T,st,host,peers,wait,ayri})};
})();
