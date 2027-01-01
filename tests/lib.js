// Otagora test ortak kütüphanesi: test sunucusu, ffmpeg ile üretilen test videoları, tarayıcı yardımcıları.
// Video dosyaları depoya konmaz; ilk çalıştırmada tests/.fixtures içine üretilir.
const fs=require('fs'),path=require('path'),http=require('http'),{execFileSync}=require('child_process');
const ROOT=path.join(__dirname,'..'),FIX=path.join(__dirname,'.fixtures');
let fails=0,passes=0;
function ok(c,m,extra){if(c)passes++;else fails++;console.log((c?'PASS ':'FAIL ')+m+(!c&&extra?'  → '+extra:''))}
function finish(name){console.log(`\n[${name}] ${passes} geçti, ${fails} başarısız`);process.exitCode=fails?1:0;return fails}

function ensureFixtures(){
  if(process.env.FIX_AZ)return fs.mkdirSync(FIX,{recursive:true});   // yalnızca kendi videosunu üreten testler (windows.js)
  const need=['hls/ok.m3u8','raw.ts','vod.mp4','ml/master.m3u8'].filter(f=>!fs.existsSync(path.join(FIX,f)));if(!need.length)return;
  fs.mkdirSync(path.join(FIX,'hls'),{recursive:true});
  const src=d=>['-y','-loglevel','error','-f','lavfi','-i',`testsrc=size=320x240:rate=25:duration=${d}`,'-f','lavfi','-i',`sine=frequency=440:duration=${d}`,'-c:v','libx264','-profile:v','baseline','-pix_fmt','yuv420p','-g','25','-c:a','aac','-b:a','64k'];
  const ff=a=>execFileSync('ffmpeg',a,{stdio:'inherit'});
  ff([...src(10),'-f','hls','-hls_time','2','-hls_list_size','0','-hls_segment_filename',path.join(FIX,'hls/ok%d.ts'),path.join(FIX,'hls/ok.m3u8')]);
  ff([...src(10),'-f','mpegts',path.join(FIX,'raw.ts')]);
  ff([...src(30),'-movflags','+faststart',path.join(FIX,'vod.mp4')]);
  // İki ses parçalı (eng / tur) HLS: ses dili tercihi testi için
  const ML=path.join(FIX,'ml');fs.mkdirSync(ML,{recursive:true});
  execFileSync('ffmpeg',['-y','-loglevel','error','-f','lavfi','-i','testsrc=size=320x240:rate=25:duration=10','-f','lavfi','-i','sine=frequency=440:duration=10','-f','lavfi','-i','sine=frequency=880:duration=10',
    '-map','0:v','-map','1:a','-map','2:a','-c:v','libx264','-profile:v','baseline','-pix_fmt','yuv420p','-g','25','-c:a','aac',
    '-var_stream_map','v:0,agroup:aud a:0,agroup:aud,language:eng,name:English a:1,agroup:aud,language:tur,name:Turkce',
    '-master_pl_name','master.m3u8','-f','hls','-hls_time','2','-hls_list_size','0','out_%v.m3u8'],{cwd:ML,stdio:'inherit'});
  // Yalnızca görüntü varyantı kalsın (sadece-ses varyantlarını çıkar)
  const m=fs.readFileSync(path.join(ML,'master.m3u8'),'utf8').split('\n'),o=[];for(let i=0;i<m.length;i++){if(m[i].startsWith('#EXT-X-STREAM-INF')&&!/RESOLUTION=/.test(m[i])){i++;continue}o.push(m[i])}
  fs.writeFileSync(path.join(ML,'master.m3u8'),o.join('\n'));
}

// hls.js / mpegts.js: depoda yok (proje.sh indirir). Testte npm paketinden ya da yerel kopyadan gelir.
function vendor(name){
  const local=path.join(ROOT,name);if(fs.existsSync(local))return local;
  const rel={'hls.min.js':'hls.js/dist/hls.min.js','mpegts.js':'mpegts.js/dist/mpegts.js'}[name];
  const paths=[ROOT,process.env.TEST_DEPS||''].filter(Boolean);
  try{return require.resolve(rel,{paths})}catch(e){return null}
}

const CT={'.html':'text/html; charset=utf-8','.js':'text/javascript','.woff2':'font/woff2','.m3u8':'application/vnd.apple.mpegurl','.ts':'video/mp2t','.mp4':'video/mp4','.m3u':'audio/x-mpegurl','.xml':'application/xml','.json':'application/json'};
function sendFile(q,r,f){
  if(!f||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.writeHead(404);return r.end()}
  const st=fs.statSync(f),h={'content-type':CT[path.extname(f)]||'application/octet-stream','accept-ranges':'bytes'};
  const m=/bytes=(\d*)-(\d*)/.exec(q.headers.range||'');
  if(m){const s=m[1]?+m[1]:0,e=m[2]?Math.min(+m[2],st.size-1):st.size-1;r.writeHead(206,{...h,'content-range':`bytes ${s}-${e}/${st.size}`,'content-length':e-s+1});return fs.createReadStream(f,{start:s,end:e}).pipe(r)}
  r.writeHead(200,{...h,'content-length':st.size});fs.createReadStream(f).pipe(r)
}
// routes: (url, req, res) => true ise istek işlendi demektir (sahte Xtream vb. için)
function startServer(routes){
  ensureFixtures();
  return new Promise(res=>{
    const srv=http.createServer((q,r)=>{
      const u=decodeURIComponent(q.url.split('?')[0]);r.setHeader('Access-Control-Allow-Origin','*');
      if(routes&&routes(u,q,r))return;
      if(u=='/appterms.js'&&!srv.kosul){r.writeHead(404);return r.end()} // ilk açılış onayı yalnızca kosul.js testinde gösterilir (metin yüklenemezse uygulama engellenmez)
      if(u=='/hls.min.js'||u=='/mpegts.js')return sendFile(q,r,vendor(u.slice(1)));
      if(u.startsWith('/fx/'))return sendFile(q,r,path.join(FIX,u.slice(4)));
      if(/^\/bad\/.*\.m3u8$/.test(u)){r.writeHead(200,{'content-type':'text/html'});return r.end('<html>error</html>')}
      if(/^\/(bad|raw)\//.test(u))return sendFile(q,r,path.join(FIX,'raw.ts'));
      if(u.startsWith('/lim/')){r.writeHead(403);return r.end('limit')}
      if(u.startsWith('/nf/')){r.writeHead(404);return r.end('yok')}
      const f=path.join(ROOT,u=='/'?'index.html':u);if(!f.startsWith(ROOT)){r.writeHead(403);return r.end()}
      sendFile(q,r,f)
    }).listen(0,'127.0.0.1',()=>res({url:`http://127.0.0.1:${srv.address().port}/`,srv,close:()=>srv.close()}))
  })
}

// Açık kaynak Chromium'da H.264/AAC yok; CI'da PW_CHANNEL=chrome ile Google Chrome kullanılır.
// Dış internet, istek yakalama (route) yerine DNS kuralıyla kapatılır: Chrome'da route, Worker isteklerini askıda bırakabiliyor.
const ARGS=['--host-resolver-rules=MAP * ~NOTFOUND , EXCLUDE 127.0.0.1 , EXCLUDE 10.* , EXCLUDE 172.* , EXCLUDE 192.168.*'];
async function browser(ek=[]){const {chromium}=require('playwright'),ch=process.env.PW_CHANNEL;
  // ESKI=<klasör>: ucuz Android TV'lerdeki eski WebView motoru (Chrome 83) ile çalıştır
  if(process.env.ESKI){const d=process.env.ESKI;return chromium.launch({executablePath:path.join(d,'chromium'),args:[...ARGS,...ek,'--no-proxy-server'],env:{...process.env,LD_LIBRARY_PATH:d+'/lib:'+d}})}
  if(ch){try{return await chromium.launch({channel:ch,args:[...ARGS,...ek]})}catch(e){console.log('UYARI: '+ch+' açılamadı, Chromium kullanılıyor: '+e.message.split('\n')[0])}}
  return chromium.launch({args:[...ARGS,...ek]})}
// Uygulamayı açar; dış internet istekleri engellenir. init: sayfa yüklenmeden önce çalışacak kod (ör. eski localStorage verisi)
async function openApp(b,url,{locale='tr-TR',init,viewport={width:1280,height:720}}={}){
  const c=await b.newContext({locale,viewport});const p=await c.newPage();const errs=[];
  p.on('pageerror',e=>errs.push(e.message));
  if(init)await p.addInitScript(init);
  await p.goto(url);if(!await until(p,()=>typeof play=='function'&&typeof slots!='undefined',null,15000))throw new Error('uygulama açılmadı');
  await p.waitForTimeout(1200);
  return {c,p,errs};
}
const sleep=ms=>new Promise(r=>setTimeout(r,ms));
// waitForFunction yerine basit yoklama: yeni Chrome sürümlerinde waitForFunction hemen hata verebiliyor.
async function until(p,fn,arg,ms=15000){const t0=Date.now();let last='';while(Date.now()-t0<ms){try{if(await p.evaluate(fn,arg))return true}catch(e){last=e.message.split('\n')[0]}await sleep(250)}if(last)console.log('  (bekleme son hata: '+last+')');return false}
module.exports={ROOT,FIX,ok,finish,ensureFixtures,vendor,startServer,browser,openApp,sleep,until};
