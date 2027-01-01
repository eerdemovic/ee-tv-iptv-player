// Android TV öykünücüsü için yerel yayın sunucusu: gerçek IPTV sunucusu gibi kısa bir ön yükleme verip sonra gerçek zamanda akıtır.
const http=require('http'),fs=require('fs'),path=require('path'),os=require('os'),{execFileSync}=require('child_process');
const D=path.join(os.tmpdir(),'eetv-yayin');fs.mkdirSync(D,{recursive:true});
const uret=(ad,hz,ses,ek=[])=>{const f=path.join(D,ad+'.ts');if(!fs.existsSync(f))execFileSync('ffmpeg',['-y','-loglevel','error','-f','lavfi','-i','testsrc2=size=1280x720:rate='+hz,'-f','lavfi','-i','sine=frequency=440','-t','90','-c:v','libx264','-preset','veryfast','-b:v','3M','-maxrate','3M','-bufsize','3M','-pix_fmt','yuv420p','-g',String(hz),'-c:a',ses,'-ac','2',...ek,'-f','mpegts',f]);return f};
const F={50:uret('50',50,'aac'),25:uret('25',25,'aac'),ac3:uret('ac3',25,'ac3')};
const H=path.join(D,'hls');if(!fs.existsSync(H)){fs.mkdirSync(H);execFileSync('ffmpeg',['-y','-loglevel','error','-i',F[25],'-c','copy','-f','hls','-hls_time','4','-hls_list_size','0',path.join(H,'a.m3u8')])}
const akit=(f,r,sn)=>{const b=fs.readFileSync(f),hiz=b.length/90;let p=Math.floor(hiz*4/188)*188;r.writeHead(200,{'content-type':'video/mp2t'});r.write(b.subarray(0,p));const t0=Date.now(),t=setInterval(()=>{if(sn&&Date.now()-t0>sn*1000){clearInterval(t);r.destroy();return}const h=Math.min(b.length,Math.floor(hiz*(4+(Date.now()-t0)/1000)/188)*188);if(h>p){r.write(b.subarray(p,h));p=h}if(p>=b.length-188){clearInterval(t);r.end()}},100);r.on('close',()=>clearInterval(t))};
let acik=0,kes=0;
http.createServer((q,r)=>{const u=q.url.split('?')[0];r.setHeader('access-control-allow-origin','*');console.log(new Date().toISOString().slice(11,19),q.method,u.replace(/gizli/g,'***'),'ua='+(/Chrome\/[\d.]+/.exec(q.headers['user-agent']||'')||['?'])[0]);
  const m=/^\/live\/ali\/gizli\/(\w+)\.ts$/.exec(u);
  if(m&&m[1]=='red'){r.writeHead(403);return r.end()}
  if(m&&m[1]=='kes'){kes++;return akit(F[25],r,kes==1?6:0)}
  if(m&&F[m[1]]){acik++;r.on('close',()=>acik--);return akit(F[m[1]],r)}
  if(u.startsWith('/hls/')){const f=path.join(H,path.basename(u));if(fs.existsSync(f)){r.writeHead(200,{'content-type':u.endsWith('m3u8')?'application/vnd.apple.mpegurl':'video/mp2t'});return fs.createReadStream(f).pipe(r)}}
  if(u=='/kesn'){r.end(String(kes));return}
  if(u=='/acik'){r.end(String(acik));return}
  if(u=='/player_api.php'){r.end(JSON.stringify({episodes:{'1':[{episode_num:1},{episode_num:4}],'2':[{episode_num:2}]}}));return}
  if(u=='/liste.m3u'){r.end('#EXTM3U\n#EXTINF:-1 group-title="Ulusal",Kanal Bir\nhttp://ornek.test/1.ts\n');return}
  r.writeHead(404);r.end()}).listen(8099,'0.0.0.0',()=>console.log('hazır'));
