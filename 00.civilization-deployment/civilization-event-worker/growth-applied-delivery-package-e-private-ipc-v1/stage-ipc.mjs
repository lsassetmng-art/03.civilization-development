// Dedicated D ingress. OS DAC boundary; no TCP or role/SQL interface.
import net from 'node:net';
import {lstatSync,chmodSync} from 'node:fs';
import {protectedParent,safeEnvironment} from '../growth-applied-delivery-package-d-signer-process-v1/local-path.mjs';
import {need,exact,request,parseRequest,result,unknown,encode,decode,MAX_REQUEST,MAX_RESPONSE,DEADLINE} from './ipc-protocol.mjs';
function endpoint(input){const e=exact(input,['path','uid','gid','clientUid','clientGid']);need([e.uid,e.gid,e.clientUid,e.clientGid].every(x=>Number.isSafeInteger(x)&&x>0)&&e.uid!==e.clientUid&&e.gid!==e.clientGid&&typeof e.path==='string'&&Buffer.byteLength(e.path)<104&&safeEnvironment());protectedParent(e.path,e.uid,e.gid,0o750);return e;}
function socketCheck(e){protectedParent(e.path,e.uid,e.gid,0o750);const s=lstatSync(e.path);need(s.isSocket()&&s.uid===e.uid&&s.gid===e.gid&&(s.mode&0o7777)===0o660)}
function collect(s,max,done){let chunks=[],size=0,ended=false;s.on('data',b=>{size+=b.length;if(ended||size>max){s.destroy();return;}chunks.push(b)});s.once('end',()=>{ended=true;try{const raw=Buffer.concat(chunks,size);chunks=[];done(decode(raw,max))}catch{s.destroy()}});}
export async function listenStagePort(input,executor){const e=endpoint(input),d=exact(executor,['preflight','execute']);need(typeof d.preflight==='function'&&typeof d.execute==='function'&&process.getuid()===e.uid&&process.getgid()===e.gid&&process.umask()===0o077);
 try{lstatSync(e.path);throw Error('PATH_EXISTS')}catch(err){need(err.code==='ENOENT')}
 let ready=false,stopping=false,active=null;const tasks=new Set();
 const server=net.createServer({allowHalfOpen:true},s=>{
  if(!ready||stopping||active!==null){s.destroy();return;}active=s;let job=null,closed=false;const timer=setTimeout(()=>s.destroy(),DEADLINE);
  const release=()=>{if(closed&&job===null&&active===s)active=null};
  s.on('error',()=>s.destroy());s.once('close',()=>{closed=true;clearTimeout(timer);release()});
  collect(s,MAX_REQUEST,v=>{if(closed||s.destroyed||stopping){s.destroy();return;}let q;try{q=parseRequest(v)}catch{s.destroy();return;}
   job=Promise.resolve().then(async()=>{if(closed||s.destroyed||stopping)return;let r;try{r=q.method==='preflight'?await d.preflight(q.request):await d.execute(q.request,q.prior_operation_id)}catch{r=q.method==='preflight'?false:unknown()}
    if(!closed&&!s.destroyed){try{s.end(encode(result(q.method,r),MAX_RESPONSE))}catch{s.destroy()}}
   }).finally(()=>{tasks.delete(job);job=null;release()});tasks.add(job);
  });
 });
 server.on('error',()=>{ready=false;active?.destroy()});
 await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(e.path,()=>{server.removeListener('error',reject);resolve()})});
 try{chmodSync(e.path,0o660);socketCheck(e);ready=true}catch(err){await new Promise(r=>server.close(r));throw err}
 return Object.freeze({async close(){stopping=true;ready=false;active?.destroy();await new Promise((r,j)=>server.close(err=>err?j(err):r()));await Promise.all([...tasks]);}});
}
export function createStagePortClient(input){const e=endpoint(input);const groups=new Set(process.getgroups());need(process.getuid()===e.clientUid&&process.getgid()===e.clientGid&&groups.has(e.gid)&&[...groups].every(g=>g===e.gid||g===e.clientGid));let busy=false;
 async function call(method,packet,prior){const fallback=()=>method==='preflight'?false:unknown();if(busy)return fallback();busy=true;try{socketCheck(e);const payload=encode(request(method,packet,prior),MAX_REQUEST);
   return await new Promise(resolve=>{let s,timer,finished=false;function finish(v){if(finished)return;finished=true;clearTimeout(timer);s?.destroy();resolve(v)}try{s=net.createConnection({path:e.path,allowHalfOpen:true});timer=setTimeout(()=>finish(fallback()),DEADLINE);s.on('error',()=>finish(fallback()));s.on('close',()=>finish(fallback()));collect(s,MAX_RESPONSE,v=>finish(result(method,v)));s.once('connect',()=>s.end(payload));}catch{finish(fallback())}});
  }catch{return fallback()}finally{busy=false}}
 return Object.freeze({preflight:packet=>call('preflight',packet,null),execute:(packet,prior)=>call('execute',packet,prior)});
}
