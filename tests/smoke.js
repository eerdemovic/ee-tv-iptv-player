// Otagora smoke testleri: node tests/smoke.js  (Playwright + Chromium gerekir)
// Statik kontroller + tarayıcıda açılış, dil, geri tuşu ve Girişi atla mantığı.
const fs=require('fs'),path=require('path'),http=require('http'),vm=require('vm');
const ROOT=path.join(__dirname,'..');let fail=0;
const ok=(c,m)=>{console.log((c?'PASS ':'FAIL ')+m);if(!c)fail++};
const html=fs.readFileSync(path.join(ROOT,'index.html'),'utf8');
// 1) Statik: tüm satır içi scriptler derlenebilmeli
const scripts=[...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map(m=>m[1]);
let syn=true;for(const s of scripts){try{new vm.Script(s)}catch(e){syn=false;console.log(e.message)}}ok(syn,`${scripts.length} script sözdizimi`);
// 2) Çeviri sözlüğü: 10 dil, boş değer yok
const m=html.match(/<script>window\.I18N=([\s\S]*?)<\/script>/);let D={};try{D=JSON.parse(m[1])}catch(e){}
const langs=['en','zh','hi','es','fr','ar','bn','pt','ru','ur'];
ok(langs.every(l=>D[l]&&Object.keys(D[l]).length>400),'I18N 10 dil, dil başına >400 metin');
ok(langs.every(l=>Object.values(D[l]||{}).every(v=>typeof v=='string'&&v.length)),'I18N boş çeviri yok');
// 3) Yazı tipi dosyaları
ok([...html.matchAll(/url\((fonts\/[^)]+)\)/g)].every(x=>fs.existsSync(path.join(ROOT,x[1]))),'gömülü yazı tipi dosyaları mevcut');
// 4) Tarayıcı testleri
const srv=http.createServer((q,r)=>{if(q.url.startsWith('/appterms.js')){r.writeHead(404);return r.end()}const f=path.join(ROOT,decodeURIComponent(q.url.split('?')[0]).replace(/^\/$/,'/index.html'));
 if(!f.startsWith(ROOT)||!fs.existsSync(f)||fs.statSync(f).isDirectory()){r.writeHead(404);return r.end()}
 const ct={'.html':'text/html; charset=utf-8','.js':'text/javascript','.woff2':'font/woff2'}[path.extname(f)]||'application/octet-stream';r.writeHead(200,{'content-type':ct});fs.createReadStream(f).pipe(r)}).listen(0,async()=>{
 const url=`http://127.0.0.1:${srv.address().port}/`;let chromium;try{({chromium}=require('playwright'))}catch(e){console.log('SKIP tarayıcı testleri (playwright yok)');return done()}
 const b=await chromium.launch();try{
  async function open(locale){const c=await b.newContext({locale,viewport:{width:1280,height:720}});const p=await c.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));
   await p.route(/^https?:\/\/(?!127\.0\.0\.1)/,r=>r.abort());await p.goto(url);await p.waitForTimeout(4500);return {c,p,errs}}
  let {c,p,errs}=await open('tr-TR');
  ok(await p.evaluate(()=>!!document.querySelector('#v-home .wel')),'liste yokken hoş geldin ekranı');
  ok(await p.evaluate(()=>document.documentElement.lang=='tr'),'Türkçe cihazda dil tr');
  ok(await p.evaluate(()=>getComputedStyle(document.body).fontFamily.startsWith('EEInter')),'sabit yazı tipi EEInter');
  ok(await p.evaluate(async()=>{await document.fonts.ready;return document.fonts.check('16px EEInter')}),'EEInter yüklendi');
  ok(await p.evaluate(()=>{const c={k:'series',is:5,ie:60},d={k:'series'},f=x=>!!(x.k!='live'&&x.ie>0&&10>=x.is&&10<x.ie-2);return f(c)&&!f(d)&&typeof introOf=='function'&&introOf({intro_start:5,intro_end:60}).ie==60&&!introOf({}).ie}),'Girişi atla yalnızca işaretli intro ile');
  ok(await p.evaluate(()=>{TV=true;const a=window.onBack(),b2=window.onBack();return a===true&&b2===false}),'geri tuşu: ilk basış uyarı, ikinci çıkış');
  ok(!errs.length,'sayfa hatası yok (tr) '+errs.join(' | '));await c.close();
  ({c,p,errs}=await open('en-US'));
  ok(await p.evaluate(()=>document.documentElement.lang=='en'&&/Welcome to Otagora/.test(document.body.innerText)),'İngilizce cihazda arayüz İngilizce');
  ok(!errs.length,'sayfa hatası yok (en) '+errs.join(' | '));await c.close();
  ({c,p,errs}=await open('ar'));ok(/Otagora/.test(await p.evaluate(()=>document.querySelector('.wh').textContent))&&!errs.length,'Arapça açılış');await c.close();
 }catch(e){ok(false,'tarayıcı testi: '+e.message)}await b.close();done()});
function done(){srv.close();console.log(fail?`\n${fail} test BAŞARISIZ`:'\nTüm testler geçti');process.exit(fail?1:0)}
