// Fixed-purpose local IPC. One canonical request per connection; no retries, no body or key input.
import net from 'node:net';
import {lstatSync,chmodSync} from 'node:fs';
import {protectedParent} from './local-path.mjs';
import {signerRequest} from '../growth-applied-delivery-package-d-claim-bound-signer-v1/claim-bound-signer.mjs';
const fail=()=>{throw Error('R37D_SIGNER_IPC_HOLD')};
const need=x=>{if(!x)fail()};
const requestWire=q=>{q=signerRequest(q);return JSON.stringify({operation_id:q.operation_id,canonical_sha256:q.canonical_sha256})+'\n'};
const responseWire=(q,r)=>{need(r&&Object.getPrototypeOf(r)===Object.prototype&&Reflect.ownKeys(r).length===3&&r.operation_id===q.operation_id&&r.canonical_sha256===q.canonical_sha256&&typeof r.signature==='string'&&/^[A-Za-z0-9_-]{86}$/.test(r.signature));const b=Buffer.from(r.signature,'base64url');need(b.length===64&&b.toString('base64url')===r.signature);return JSON.stringify({operation_id:q.operation_id,canonical_sha256:q.canonical_sha256,signature:r.signature})+'\n'};
const parse=(b,wire)=>{const s=b.toString('utf8'),v=JSON.parse(s);need(Buffer.from(s).equals(b)&&wire(v)===s);return v};
function pathCheck(path,uid,gid){need(typeof path==='string'&&Buffer.byteLength(path)<104);protectedParent(path,uid,gid,0o750);}
export async function listenSigner({path,signer,uid,gid,timeoutMs=8000}={}){
 need(process.getuid?.()===uid&&process.getgid?.()===gid&&process.getgroups?.().every(g=>g===gid)&&typeof signer?.issue==='function'&&Number.isInteger(timeoutMs)&&timeoutMs>=100&&timeoutMs<=15000);pathCheck(path,uid,gid);
 // No unlink of pre-existing sockets, including stale sockets: supervisor must reconcile.
 let absent=false;try{lstatSync(path)}catch(e){if(e.code==='ENOENT')absent=true;else throw e}need(absent);
 const peers=new Set();let busy=false;const server=net.createServer({allowHalfOpen:true},s=>{
  peers.add(s);const deadline=setTimeout(()=>s.destroy(),timeoutMs);s.on('error',()=>s.destroy());s.on('close',()=>{clearTimeout(deadline);peers.delete(s)});if(busy||peers.size>8){s.destroy();return}let chunks=[],n=0;
  s.on('data',b=>{n+=b.length;if(n>256){s.destroy();return}chunks.push(b)});
  s.on('end',async()=>{if(s.destroyed||busy){s.destroy();return}busy=true;try{const q=parse(Buffer.concat(chunks),requestWire),r=await signer.issue(q);if(!s.destroyed)s.end(responseWire(q,r));}catch{s.destroy()}finally{busy=false}});
 });
 await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(path,()=>{server.removeListener('error',reject);resolve()})});
 try{chmodSync(path,0o660);const st=lstatSync(path);need(st.isSocket()&&st.uid===uid&&st.gid===gid&&(st.mode&0o7777)===0o660)}catch(e){await new Promise(r=>server.close(r));throw e}
 return Object.freeze({async close(){for(const s of peers)s.destroy();await new Promise((r,j)=>server.close(e=>e?j(e):r()))}});
}
export function createSignerIpcClient({path,uid,gid,timeoutMs=10000}={}){
 need(Number.isInteger(timeoutMs)&&timeoutMs>=100&&timeoutMs<=20000&&process.getuid?.()!==uid&&process.getuid?.()>0&&process.getgroups?.().includes(gid));
 return async input=>{const q=signerRequest(input),wire=requestWire(q);pathCheck(path,uid,gid);const st=lstatSync(path);need(st.isSocket()&&st.uid===uid&&st.gid===gid&&(st.mode&0o7777)===0o660);
  return new Promise((resolve,reject)=>{let done=false,n=0,chunks=[];const s=net.createConnection({path,allowHalfOpen:true});const finish=(v,e)=>{if(done)return;done=true;clearTimeout(timer);s.destroy();e?reject(Error('R37D_SIGNER_IPC_HOLD')):resolve(v)};const timer=setTimeout(()=>finish(null,true),timeoutMs);
   s.on('connect',()=>s.end(wire));s.on('data',b=>{n+=b.length;if(n>512)finish(null,true);else chunks.push(b)});s.on('error',()=>finish(null,true));s.on('end',()=>{try{finish(parse(Buffer.concat(chunks),v=>responseWire(q,v)),false)}catch{finish(null,true)}});s.on('close',()=>finish(null,true));
  });
 };
}
