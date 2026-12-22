// Televizyonların fabrikadan çıktığı eski WebView motorlarını hazırlar.
// Kullanım: node tests/eski-motor.js <klasör> [paket@sürüm]   → ESKI=<klasör> node tests/<ad>.js  ya da  node tests/motorlar.js <klasör>…
const fs=require('fs'),path=require('path'),zlib=require('zlib'),{execFileSync}=require('child_process');
const d=path.resolve(process.argv[2]||'.eski'),pk=process.argv[3]||'chrome-aws-lambda@3.1.1';fs.mkdirSync(d,{recursive:true});
if(!fs.existsSync(path.join(d,'chromium'))){
  execFileSync('npm',['i','--prefix',d,'--no-save','--ignore-scripts','--no-audit','--no-fund','--loglevel=error','--legacy-peer-deps',pk,'puppeteer-core@3.1.0'],{stdio:'inherit',env:{...process.env,PUPPETEER_SKIP_CHROMIUM_DOWNLOAD:'1',PUPPETEER_SKIP_DOWNLOAD:'1'}});
  const b=path.join(d,'node_modules',pk.replace(/@[^@]*$/,''),'bin');
  for(const f of fs.readdirSync(b).filter(x=>x.endsWith('.br'))){const r=zlib.brotliDecompressSync(fs.readFileSync(path.join(b,f)));
    if(/\.tar\.br$/.test(f)){const t=path.join(d,f.slice(0,-3));fs.writeFileSync(t,r);execFileSync('tar',['xf',t,'-C',d]);fs.unlinkSync(t)}else fs.writeFileSync(path.join(d,/^chromium/.test(f)?'chromium':f.slice(0,-3)),r,{mode:0o755})}
}
console.log('hazır: '+pk+' → '+d);
