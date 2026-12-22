// Ucuz Android TV'lerdeki eski WebView motorunu (Chromium 83) hazırlar. Kullanım: node tests/eski-motor.js <klasör>  → sonra ESKI=<klasör> node tests/<ad>.js
const fs=require('fs'),path=require('path'),zlib=require('zlib'),{execFileSync}=require('child_process');
const d=path.resolve(process.argv[2]||'.eski');fs.mkdirSync(d,{recursive:true});
if(!fs.existsSync(path.join(d,'chromium'))){
  execFileSync('npm',['i','--prefix',d,'--no-save','--ignore-scripts','--no-audit','--no-fund','chrome-aws-lambda@3.1.1'],{stdio:'inherit',env:{...process.env,PUPPETEER_SKIP_CHROMIUM_DOWNLOAD:'1'}});
  const b=path.join(d,'node_modules/chrome-aws-lambda/bin');
  for(const f of ['swiftshader.tar','aws.tar']){const t=path.join(d,f);fs.writeFileSync(t,zlib.brotliDecompressSync(fs.readFileSync(path.join(b,f+'.br'))));execFileSync('tar',['xf',t,'-C',d]);fs.unlinkSync(t)}
  fs.writeFileSync(path.join(d,'chromium'),zlib.brotliDecompressSync(fs.readFileSync(path.join(b,'chromium.br'))),{mode:0o755});
}
console.log('hazır: '+d);
