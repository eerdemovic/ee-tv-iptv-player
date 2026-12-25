const fs=require('fs'),path=require('path'),L=require(path.join(process.env.EETV_ROOT||process.cwd(),'tests/lib'));
const D=__dirname,{sleep,until}=L;
const cache={};
function xt(user){if(cache[user])return cache[user];const J=JSON.stringify,cats=(p,n)=>J(Array.from({length:n},(_,i)=>({category_id:String(i+1),category_name:`${['TR','DE','UK','FR','AR'][i%5]} | ${p} ${i}`})));
 const W='Kara Gece Son Yol Mavi Deniz Uzak Şehir Büyük İhanet Kayıp Zaman Sessiz Tanık'.split(' '),t=i=>W[i%14]+' '+W[(i*7+3)%14]+' '+W[(i*13+5)%14]+' '+i,plot='Bir ailenin yıllar süren hesaplaşmasını anlatan, sürprizlerle dolu sürükleyici bir hikâye. '.repeat(3);
 const NL=10000,NM=30000,NS=8000;
 return cache[user]={get_live_categories:cats('Kanal',150),get_vod_categories:cats('Film',120),get_series_categories:cats('Dizi',80),
 get_live_streams:J(Array.from({length:NL},(_,i)=>({num:i+1,name:`TR: ${user} Kanal ${i} HD`,stream_type:'live',stream_id:i+1,stream_icon:`http://logo.${user}.test/images/kanal/${i}/logo_buyuk_${i}.png`,epg_channel_id:'kanal'+i+'.tr',added:'1700000000',category_id:String(i%150+1),tv_archive:0}))),
 get_vod_streams:J(Array.from({length:NM},(_,i)=>({num:i+1,name:`${t(i)} (${1990+i%35})`,stream_type:'movie',stream_id:i+100001,stream_icon:`http://image.${user}.test/t/p/w600_and_h900_bestv2/afis${i}abcdefghij.jpg`,rating:(i%100)/10,added:String(1700000000+i),category_id:String(i%120+1),container_extension:'mkv'}))),
 get_series:J(Array.from({length:NS},(_,i)=>({num:i+1,name:t(i*3),series_id:i+1,cover:`http://image.${user}.test/t/p/w600_and_h900_bestv2/dizi${i}abcdefghij.jpg`,plot,genre:'Dram, Aksiyon',releaseDate:'2019-01-01',rating:'7.1',last_modified:String(1700000000+i),category_id:String(i%80+1)}))),
 '':J({user_info:{username:user,allowed_output_formats:['ts']}})}}
function epgXml(ch,days,desc){const z=n=>String(n).padStart(2,'0'),f=t=>{const d=new Date(t);return d.getUTCFullYear()+z(d.getUTCMonth()+1)+z(d.getUTCDate())+z(d.getUTCHours())+z(d.getUTCMinutes())+'00 +0000'};const o=['<?xml version="1.0"?><tv>'];const t0=Math.floor(Date.now()/36e5)*36e5-24*36e5;let n=0;
 for(let c=0;c<ch;c++)for(let h=0;h<days*24;h++){n++;o.push(`<programme start="${f(t0+h*36e5)}" stop="${f(t0+(h+1)*36e5)}" channel="kanal${c}.tr"><title lang="tr">Program ${c} &amp; ${h}</title><desc lang="tr">${desc}</desc></programme>`)}o.push('</tv>');return{x:o.join('\n'),n}}
async function ac(html,opt={}){const srv=await L.startServer((u,q,r)=>{if(u=='/'){r.writeHead(200,{'content-type':'text/html; charset=utf-8'});r.end(fs.readFileSync(path.resolve(html)));return true}
  if(u.endsWith('player_api.php')){const s=new URL(q.url,'http://x').searchParams;r.writeHead(200,{'content-type':'application/json'});r.end(xt(s.get('username'))[s.get('action')||'']||'[]');return true}
  if(u=='/epg.xml'&&opt.epg){r.writeHead(200,{'content-type':'application/xml'});r.end(opt.epg.x);return true}});
 const b=await L.browser();const c=await b.newContext({locale:'tr-TR',viewport:{width:1280,height:720}});const p=await c.newPage();const errs=[];p.on('pageerror',e=>errs.push(e.message));p.on('crash',()=>errs.push('CRASH'));
 await p.addInitScript(()=>{window.AndroidBridge={isTv:()=>true,nvOk:()=>false,pairStart:()=>'',pairStop(){},pairReply(){}}});
 const go=async()=>{await p.goto(srv.url);await until(p,()=>typeof play=='function'&&!document.querySelector('#intro'),null,40000)};await go();
 const kap=async()=>{await b.close();srv.close()};return{srv,b,c,p,errs,go,kap}}
const st=f=>{try{return fs.readFileSync(f,'utf8')}catch(e){return''}};
function rend(){let best=null;for(const d of fs.readdirSync('/proc')){if(!/^\d+$/.test(d))continue;const c=st(`/proc/${d}/cmdline`);if(!c.includes('--type=renderer'))continue;const s=st(`/proc/${d}/status`),g=k=>+((new RegExp(k+':\\s+(\\d+)').exec(s)||[])[1]||0)/1024;const o={pid:d,rss:g('VmRSS'),hwm:g('VmHWM'),anon:g('RssAnon')};if(!best||o.rss>best.rss)best=o}return best}
const reset=()=>{const r=rend();try{fs.writeFileSync(`/proc/${r.pid}/clear_refs`,'5')}catch(e){console.log('reset yok',e.message)}};
const med=a=>{a=a.slice().sort((x,y)=>x-y);return a[a.length>>1]},oz=a=>`${med(a).toFixed(0)} [${Math.min(...a).toFixed(0)}–${Math.max(...a).toFixed(0)}]`;
module.exports={L,sleep,until,ac,rend,reset,oz,epgXml};
