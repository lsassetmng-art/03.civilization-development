// Private coordinator-to-role RPC. Fixed semantic operations only, one TX per socket.
import net from 'node:net';
import {lstatSync,chmodSync} from 'node:fs';
import {protectedParent,safeEnvironment} from '../growth-applied-delivery-package-d-signer-process-v1/local-path.mjs';
import {prepareReservation} from '../growth-applied-delivery-package-c-global-reservation-v1/reservation.mjs';
import {recoverySelector} from '../growth-applied-delivery-package-c-recovery-reader-v1/recovery-reader.mjs';
const need=x=>{if(!x)throw Error('R37D_ROLE_IPC_HOLD')};
const failure=()=>Error('R37D_ROLE_IPC_HOLD');
export const roleNames=Object.freeze(['issuer','dispatch','peer','relay','persona_reader','civilization_reader']);
const base={lock:0,check:0,finish:1,rollback:0,close:0,readFence:1,readAttempt:1,'authority.read':2};
const p={'authority.readApproval':1,'authority.readInitialHistory':1,'authority.requirePin':2,'authority.session':1,'authority.active':4,'ledger.read':1,'ledger.readDispatch':1,'reservation.read':1};
const c={'authority.actor':2,'authority.target':1};
const map=Object.freeze({issuer:{...base,...p,'ledger.claim':2,'ledger.record':2,'reservation.reservePrepared':2},dispatch:{...base,...p,'ledger.claimDispatch':2,write:2},peer:{...base,...c},relay:{...base,...c,write:2},persona_reader:{read:1,close:0},civilization_reader:{read:1,close:0}});
const limit=40*1024*1024, maxCalls=2048, lifetime=120000;
const plain=x=>x&&Object.getPrototypeOf(x)===Object.prototype;
function endpoint(e){need(plain(e)&&Object.keys(e).sort().join(',')==='gid,path,uid'&&Number.isInteger(e.uid)&&e.uid>0&&Number.isInteger(e.gid)&&e.gid>0&&typeof e.path==='string'&&Buffer.byteLength(e.path)<104);protectedParent(e.path,e.uid,e.gid,0o750);return e}
function checkSocket(e){const s=lstatSync(e.path);need(s.isSocket()&&s.uid===e.uid&&s.gid===e.gid&&(s.mode&0o7777)===0o660)}
function wire(x){const b=Buffer.from(JSON.stringify(x)+'\n');need(b.length<=limit);return b}
// A frame is exactly one JSON line. Reject pipelining, trailing bytes and oversized messages.
function frames(s,onFrame){let chunks=[],n=0;s.on('data',b=>{try{const k=b.indexOf(10);need(k<0||k===b.length-1);n+=b.length;need(n<=limit);chunks.push(b);if(k>=0){const raw=Buffer.concat(chunks,n);chunks=[];n=0;const v=JSON.parse(raw.toString('utf8'));need(wire(v).equals(raw));onFrame(v)}}catch{s.destroy()}})}
function callTarget(t,name,args){const [a,b]=name.split('.');const obj=b?t[a]:t,fn=obj?.[b??a];need(typeof fn==='function');return fn.apply(obj,args)}
export async function listenRole({role,endpoint:e,open}={}){
 need(Object.hasOwn(map,role)&&typeof open==='function'&&safeEnvironment());endpoint(e);need(process.getuid()===e.uid&&process.getgid()===e.gid&&process.getgroups().every(g=>g===e.gid));
 try{lstatSync(e.path);throw failure()}catch(err){need(err.code==='ENOENT')}
 const peers=new Set(),tasks=new Set();let stopping=false;
 const server=net.createServer(s=>{if(stopping||peers.size>=2){s.destroy();return}peers.add(s);let tx=null,busy=false,seq=0,closed=false,finished=false,aborted=false;const timer=setTimeout(()=>s.destroy(),lifetime);let pending=Promise.resolve();
  const cleanup=async()=>{if(tx){try{if(!finished&&typeof tx.rollback==='function')await tx.rollback()}catch{}try{await tx.close?.()}catch{}tx=null}};
  s.on('error',()=>s.destroy());s.on('close',()=>{closed=true;clearTimeout(timer);const task=pending.finally(cleanup).finally(()=>{peers.delete(s);tasks.delete(task)});tasks.add(task)});
  frames(s,v=>{if(busy||closed){s.destroy();return}busy=true;pending=(async()=>{try{
    need(plain(v)&&Object.keys(v).join(',')==='id,method,args'&&v.id===++seq&&seq<=maxCalls&&typeof v.method==='string'&&Array.isArray(v.args));
    let result=null;if(seq===1){need(v.method==='begin'&&v.args.length===1&&v.args[0]===role);tx=await open();need(tx&&typeof tx==='object')}else{
     need(Object.hasOwn(map[role],v.method)&&v.args.length===map[role][v.method]);
     if(aborted){need(['rollback','close'].includes(v.method));}
     else{need(tx);if(v.method==='finish'){need(!finished&&['COMMIT','ROLLBACK'].includes(v.args[0]));finished=true}if(finished)need(['finish','close','rollback'].includes(v.method));if(v.method==='close'){await tx.close?.();tx=null}else{
      try{result=(await callTarget(tx,v.method,v.args))??null}catch(err){
       // No COMMIT or cleanup failure may be converted into a confirmed abort.
       if(finished||['finish','rollback','close'].includes(v.method)||typeof tx.finish!=='function')throw err;
       finished=true;try{need(await tx.finish('ROLLBACK')==='ROLLBACK');await tx.close();tx=null;aborted=true;}catch{console.error('R37D_ROLE_TX_FAILURE='+role+'|'+v.method+'|UNKNOWN');throw err;}
       console.error('R37D_ROLE_TX_FAILURE='+role+'|'+v.method+'|ROLLED_BACK');
       if(!closed&&!s.destroyed)s.write(wire({id:seq,error:'ROLLED_BACK'}));return;
      }
     }}
    }
    if(!closed&&!s.destroyed){s.write(wire({id:seq,value:result}));if(v.method==='close')s.end()}
   }catch{s.destroy()}finally{busy=false}})()});
 });
 await new Promise((r,j)=>{server.once('error',j);server.listen(e.path,()=>{server.removeListener('error',j);r()})});
 try{chmodSync(e.path,0o660);checkSocket(e)}catch(err){await new Promise(r=>server.close(r));throw err}
 return Object.freeze({async close(){stopping=true;for(const s of peers)s.destroy();await new Promise((r,j)=>server.close(err=>err?j(err):r()));await Promise.all([...tasks])}});
}
export function createRoleClient(role,e){need(Object.hasOwn(map,role)&&safeEnvironment());endpoint(e);need(process.getuid()>0&&process.getuid()!==e.uid&&process.getgroups().includes(e.gid));
 return async()=>{endpoint(e);checkSocket(e);const s=net.createConnection({path:e.path});let seq=0,pending=null,dead=false;const timer=setTimeout(()=>s.destroy(),lifetime);function fail(){dead=true;clearTimeout(timer);const p=pending;pending=null;p?.reject(failure())}s.on('error',fail);s.on('close',fail);s.on('end',()=>s.destroy());
 frames(s,v=>{try{need(pending&&plain(v)&&v.id===seq);const shape=Object.keys(v).join(',');need(shape==='id,value'||(shape==='id,error'&&v.error==='ROLLED_BACK'));const p=pending;pending=null;if(shape==='id,error')p.reject(Error('R37D_ROLE_CONFIRMED_ROLLBACK'));else p.resolve(v.value)}catch{s.destroy();fail()}});
 const rpc=(method,args=[])=>new Promise((resolve,reject)=>{try{need(!dead&&!pending&&seq<maxCalls);const data=wire({id:++seq,method,args});pending={resolve,reject};s.write(data)}catch{reject(failure());s.destroy()}});
 try{await rpc('begin',[role])}catch(err){s.destroy();throw err}
 const close=async()=>{try{await rpc('close')}finally{s.destroy()}};
 if(role.endsWith('_reader'))return Object.freeze({read:async x=>rpc('read',[recoverySelector(x)]),close});
 const fn=(name)=>(...args)=>rpc(name,args),o={authority:{},ledger:null,reservation:null};for(const k of Object.keys(map[role])){if(k==='close'||k==='reservePrepared')continue;const [a,b]=k.split('.');if(b){o[a]??={};o[a][b]=fn(k)}else o[a]=fn(k)}
 if(role==='issuer'){delete o.reservation.reservePrepared;o.reservation.reserve=command=>{const prep=prepareReservation(command,command.proof.owner);return rpc('reservation.reservePrepared',[prep.raw,prep.request])}}
 for(const k of ['authority','ledger','reservation'])if(o[k])Object.freeze(o[k]);return Object.freeze({...o,close});
 };
}
