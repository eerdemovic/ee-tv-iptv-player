// Hafif görsel karşılaştırma: ekran 16x16 piksellik bloklara indirgenir, tests/referans içindeki kayıtla karşılaştırılır.
// Amaç kayan/kaybolan/üst üste binen öğeleri yakalamak; yazı kenarı gibi küçük çizim farkları sayılmaz.
// Çalıştırma: node tests/gorsel.js        Bilerek yapılan tasarım değişikliğinden sonra: GUNCELLE=1 node tests/gorsel.js
const fs=require('fs'),path=require('path');
const {ok,finish,startServer,browser,until,sleep}=require('./lib');
const REF=path.join(__dirname,'referans'),OUT=path.join(__dirname,'.fixtures','gorsel'),UP=!!process.env.GUNCELLE;
const B=16,FARK=26,ORAN=.02;// blok boyu; bloğun değişmiş sayıldığı parlaklık farkı (0-255); izin verilen blok oranı
const T0=new Date('2026-01-15T20:20:00+03:00').getTime();
const EK={masaustu:{viewport:{width:1280,height:720}},telefon:{viewport:{width:390,height:844},isMobile:true,hasTouch:true,userAgent:'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 Chrome/130 Mobile Safari/537.36'},tv:{viewport:{width:1280,height:720},tv:1}};
function liste(u){let o='#EXTM3U\n';const G=['Ulusal','Haber','Spor','Belgesel'];
  for(let i=0;i<24;i++)o+=`#EXTINF:-1 tvg-id="k${i}" group-title="${G[i%4]}",Kanal ${i+1}\n${u}fx/hls/ok.m3u8?k=${i}\n`;
  for(let i=0;i<24;i++)o+=`#EXTINF:-1 group-title="Filmler",Deneme Filmi ${i+1} (2020)\n${u}fx/vod.mp4?f=${i}\n`;
  for(let i=0;i<12;i++)o+=`#EXTINF:-1 group-title="Diziler",Deneme Dizisi S01E${String(i+1).padStart(2,'0')}\n${u}fx/vod.mp4?d=${i}\n`;return o}
(async()=>{
  const srv=await startServer(),b=await browser();fs.mkdirSync(REF,{recursive:true});fs.mkdirSync(OUT,{recursive:true});
  const yp=await b.newPage();
  const blok=png=>yp.evaluate(async([d,B])=>{const i=new Image();i.src='data:image/png;base64,'+d;await i.decode();const w=i.width,h=i.height,c=document.createElement('canvas');c.width=w;c.height=h;const x=c.getContext('2d');x.drawImage(i,0,0);const p=x.getImageData(0,0,w,h).data,W=Math.ceil(w/B),H=Math.ceil(h/B),s=new Float64Array(W*H),n=new Uint32Array(W*H);
    for(let y=0;y<h;y++)for(let q=0;q<w;q++){const k=(y*w+q)*4,j=(y/B|0)*W+(q/B|0);s[j]+=p[k]*.3+p[k+1]*.59+p[k+2]*.11;n[j]++}return{w:W,h:H,v:[...s].map((a,j)=>Math.round(a/n[j]))}},[png.toString('base64'),B]);
  try{
    for(const [ad,{tv,...o}] of Object.entries(EK)){
      const c=await b.newContext({locale:'tr-TR',timezoneId:'Europe/Istanbul',deviceScaleFactor:1,reducedMotion:'reduce',...o});const p=await c.newPage(),errs=[];p.on('pageerror',e=>errs.push(e.message));
      await p.addInitScript(t=>{const D=Date;window.Date=class extends D{constructor(...a){a.length?super(...a):super(t)}static now(){return t}}},T0);
      if(tv)await p.addInitScript(()=>{window.AndroidBridge={isTv:()=>true}});
      await p.goto(srv.url);await until(p,()=>typeof ingest=='function'&&!document.querySelector('#intro'));
      const cek=async(ek)=>{await p.evaluate(()=>document.fonts.ready);await sleep(500);const png=await p.screenshot({animations:'disabled',caret:'hide'}),k=ad+'-'+ek,f=path.join(REF,k+'.json'),y=await blok(png);
        if(UP){fs.writeFileSync(f,JSON.stringify(y));console.log('kaydedildi '+k);return}
        if(!fs.existsSync(f))return ok(false,k+': referans yok');
        const r=JSON.parse(fs.readFileSync(f,'utf8')),fark=r.w==y.w&&r.h==y.h?y.v.filter((v,i)=>Math.abs(v-r.v[i])>FARK).length/y.v.length:1;
        if(fark>ORAN)fs.writeFileSync(path.join(OUT,k+'.png'),png);
        ok(fark<=ORAN,`${k}: değişen alan %${(fark*100).toFixed(2)} (sınır %${ORAN*100})`,'görüntü: tests/.fixtures/gorsel/'+k+'.png')};
      if(ad!='tv')await cek('karsilama');
      await p.evaluate(async m=>{document.querySelectorAll('dialog[open]').forEach(d=>d.close());S.intro1=1;await ingest({text:m},'Deneme');const n=Date.now();epg={};for(let i=0;i<24;i++)epg['k'+i]=[[n-12e5,n+24e5,'Program '+(i+1)]];homeRender()},liste(srv.url));
      for(const s of ['home','live','movie']){await p.evaluate(s=>{goPage(s);scrollTo(0,0);if(s=='live')vgRefresh()},s);if(s=='home')await p.evaluate(()=>{const h=$('#v-home .hero');h&&(h.style.visibility='hidden')});await cek({home:'ana',live:'canli',movie:'film'}[s])}
      await p.evaluate(()=>openDetail(IX.movie.all[0]));await cek('detay');await p.evaluate(()=>document.querySelectorAll('dialog[open]').forEach(d=>d.close()));
      ok(!errs.length,ad+': sayfa hatası yok',errs.join('|'));await c.close();
    }
  }catch(e){ok(false,'beklenmeyen hata',e.stack)}
  await b.close();srv.close();finish('gorsel');
})();
