// Private V4 appointment transaction orchestration. Only trusted composition roots supply ports.
// No database credential, role grant, HTTP endpoint, or authorization to consume an approval.
import {createPublicKey} from 'node:crypto';
import {types,isDeepStrictEqual} from 'node:util';
import {prepareAppointmentStorageEvidence} from '../growth-applied-delivery-execution-appointment-storage-v4/appointment-storage.mjs';
const need=x=>{if(!x)throw Error('R37C_V4_SERVICE_DENIED');};
const text=(x,n)=>typeof x==='string'&&Buffer.byteLength(x)>0&&Buffer.byteLength(x)<=n;
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const now=()=>Math.floor(Date.now()/1000);
function plain(x,depth=0){
 need(depth<=16);
 if(x===null||typeof x==='boolean'||typeof x==='string'||typeof x==='number'){need(typeof x!=='number'||Number.isFinite(x));return x;}
 need(x&&typeof x==='object'&&!types.isProxy(x));
 if(Array.isArray(x)){need(Object.getPrototypeOf(x)===Array.prototype&&x.length<=1024&&Reflect.ownKeys(x).length===x.length+1);return Object.freeze(Array.from({length:x.length},(_,i)=>{const d=Object.getOwnPropertyDescriptor(x,String(i));need(d&&d.enumerable&&Object.hasOwn(d,'value'));return plain(d.value,depth+1)}));}
 need(Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length<=128);
 return Object.freeze(Object.fromEntries(Reflect.ownKeys(x).map(k=>{need(typeof k==='string');const d=Object.getOwnPropertyDescriptor(x,k);need(d&&d.enumerable&&Object.hasOwn(d,'value'));return [k,plain(d.value,depth+1)];})));
}
function equal(a,b){need(isDeepStrictEqual(plain(a),b));}
function request(input){
 need(input&&typeof input==='object'&&!types.isProxy(input)&&Object.getPrototypeOf(input)===Object.prototype&&Reflect.ownKeys(input).length===3);
 const x=Object.fromEntries(['approval','accessToken','handoffRef'].map(k=>{const d=Object.getOwnPropertyDescriptor(input,k);need(d&&d.enumerable&&Object.hasOwn(d,'value'));return [k,d.value];}));
 need(text(x.accessToken,16384)&&hex(x.handoffRef));return x;
}
function methods(o,names){need(o&&names.every(k=>typeof o[k]==='function'));}
const flags=Object.freeze({terminal:false,clearance:false,execution_authorized:false,dispatch_resume:false,day_close:false});
function make(mode,{config,authVerifier,personaDb,civilizationDb}={}){
 need(config&&typeof config.deployment==='string'&&config.publicKey?.type==='public'&&config.publicKey.asymmetricKeyType==='ed25519');
 const trusted=Object.freeze({deployment:config.deployment,publicKey:createPublicKey({key:config.publicKey.export({format:'der',type:'spki'}),format:'der',type:'spki'})});
 methods(authVerifier,['verifyAccessToken']);methods(personaDb,['begin']);methods(civilizationDb,['begin']);
 return Object.freeze({async run(input){
  let p,c,commitSent=false,committed=false,rollbackFailed=false,cleanupConfirmed=true,output,failed=false;
  try{
   const x=request(input),v=prepareAppointmentStorageEvidence(x.approval,trusted,now()),b=v.envelope.body,e=v.event;
   const approvalRow=Object.freeze({approval_ref:e.approval_ref,event_id:e.event_id,approved_event:e,signed_envelope:v.envelope,valid_until_epoch:b.expires_at});
   const exactRecord=Object.freeze({approval:approvalRow,event:e,body:b,canonical_bytes_hex:v.canonical_bytes_hex,signature_hex:v.signature_hex,subject_operation_key_sha256:v.subject_operation_key_sha256,signed_sha256:e.evidence_sha256});
   const expectedKeys=Object.freeze({management_key_sha256:b.key_sha256,subject_operation_key_sha256:b.subject_operation_key_sha256,subject_binding_id:b.subject_binding_id,role_code:b.role_code,event_kind:b.event_kind,revokes_event_id:b.revokes_event_id});
   const fresh=()=>equal(prepareAppointmentStorageEvidence(v.envelope,trusted,now()),v);
   const claims=async()=>{const q=plain(await authVerifier.verifyAccessToken(x.accessToken));need(q&&q.aal==='aal2'&&q.sub===e.actor_persona_user_id&&q.session_id===e.actor_persona_session_id);need(Buffer.byteLength(JSON.stringify(q))<=4096);return q;};
   fresh();const first=await claims();fresh();
   p=await personaDb.begin();methods(p,['check','checkKeys','readApproval','commit','rollback','close',mode==='prepare'?'prepare':'record',...(mode==='execute'?['readRecord']:[])]);
   const check=async(proof)=>{need(await p.check(v,proof)===e.authorizing_event_id);equal(await p.checkKeys(b),expectedKeys);};
   await check(first);
   c=await civilizationDb.begin();methods(c,['actor','target','rollback','close']);
   const subjects=async()=>{need(await c.actor(x.handoffRef,b)===e.actor_binding_id);need(await c.target(b)===e.subject_binding_id);};
   await subjects();fresh();
   if(mode==='prepare'){
    need(await p.prepare(v,first)===e.approval_ref);
   }else{
    equal(await p.readApproval(e.approval_ref),approvalRow);
    need(await p.record(v,first)===e.event_id);
   }
   const reread=async()=>{equal(await p.readApproval(e.approval_ref),approvalRow);if(mode==='execute')equal(await p.readRecord(e.event_id),exactRecord);};
   await reread();const final=await claims();fresh();await check(final);await subjects();await reread();fresh();
   commitSent=true;need(await p.commit()==='COMMIT');committed=true;
   output=mode==='prepare'?{approval_ref:e.approval_ref}:{appointment_event_id:e.event_id};
  }catch{failed=true;}
  finally{
   if(p&&!commitSent)try{if(await p.rollback()!=='ROLLBACK')rollbackFailed=true;}catch{rollbackFailed=true;}
   if(c)try{if(await c.rollback()!=='ROLLBACK')cleanupConfirmed=false;}catch{cleanupConfirmed=false;}
   for(const t of [c,p])if(t)try{await t.close();}catch{cleanupConfirmed=false;}
  }
  if(committed)return Object.freeze({...output,cleanup_confirmed:cleanupConfirmed,...flags});
  need(failed);
  throw Error(commitSent?'R37C_V4_COMMIT_OUTCOME_UNKNOWN':rollbackFailed?'R37C_V4_ROLLBACK_UNCONFIRMED':!cleanupConfirmed?'R37C_V4_CLEANUP_UNCONFIRMED':'R37C_V4_SERVICE_DENIED');
 }});
}
export const createV4AppointmentPrepareService=deps=>make('prepare',deps);
export const createV4AppointmentExecuteService=deps=>make('execute',deps);
