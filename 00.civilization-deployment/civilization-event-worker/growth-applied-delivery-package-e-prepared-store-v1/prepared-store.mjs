// Owner-side immutable signing workflow. No listener, private key, credential storage or dispatch.
import {createHash} from 'node:crypto';
import {types,isDeepStrictEqual} from 'node:util';
import {operationBytes} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
import {createOperationPreparation} from '../growth-applied-delivery-package-e-operation-preparation-v1/operation-preparation.mjs';
import {actor} from '../growth-applied-delivery-package-e-stage-http-v2/stage-http.mjs';
import {uuid,digest} from '../growth-applied-delivery-package-e-stage-http-v2/wire.mjs';
const need=v=>{if(!v)throw Error('R37E_PREPARED_STORE_HOLD')};
export const sha=x=>createHash('sha256').update(x).digest('hex');
const kinds=['normal','grant','execute'];
const fields=['binding_id','civilization_id','persona_user_id','appointment_id','operation_key_sha256','civilization_session_id','persona_session_id'];
const roles={normal:'applied_delivery_consumer',grant:'applied_delivery_recovery_authorizer',execute:'applied_delivery_recovery_executor'};
const epoch=x=>Number.isSafeInteger(x)&&x>0;
const deployment=x=>typeof x==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(x);
function exact(x,ks){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})));}
function snapshot(x,depth=0,b={nodes:0,bytes:0}){need(depth<=18&&++b.nodes<=10000);if(x===null||typeof x==='boolean'||Number.isSafeInteger(x))return x;if(typeof x==='string'){b.bytes+=Buffer.byteLength(x);need(b.bytes<=16*1024*1024);return x;}need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype);const ks=Reflect.ownKeys(x);need(ks.length<=128&&ks.every(k=>typeof k==='string'&&!['__proto__','prototype','constructor','credentials','persona_access_token','civilization_session_ref','private_key','password','refresh_token','access_token'].includes(k)));const v=exact(x,ks);return Object.freeze(Object.fromEntries(ks.sort().map(k=>[k,snapshot(v[k],depth+1,b)])));}
export function pack(x){const raw=JSON.stringify(snapshot(x));need(Buffer.byteLength(raw)<=16*1024*1024);return Object.freeze({raw,sha256:sha(raw)});}
export function unpack(x){const v=exact(x,['raw','sha256']);need(typeof v.raw==='string'&&Buffer.byteLength(v.raw)<=16*1024*1024&&digest(v.sha256)&&sha(v.raw)===v.sha256);const o=snapshot(JSON.parse(v.raw));need(JSON.stringify(o)===v.raw);return o;}
const idFor=(kind,b)=>kind==='grant'?b.grant_id:b.operation_id;
function live(b,now){need(epoch(now)&&epoch(b.issued_at)&&epoch(b.expires_at)&&b.issued_at<=now&&now<b.expires_at&&b.expires_at-b.issued_at<=120);}
export function planValue(value,now){const p=exact(snapshot(value),['kind','body','canonical_bytes_hex','canonical_sha256','execution_authorized','retry_allowed','release']);need(kinds.includes(p.kind)&&p.execution_authorized===false&&p.retry_allowed===false&&p.release===false);const bytes=operationBytes(p.kind,p.body);need(p.canonical_bytes_hex===bytes.toString('hex')&&p.canonical_sha256===sha(bytes));live(p.body,now);return p;}
function envelope(kind,input,now){const e=exact(snapshot(input),['body','signature']);const raw=operationBytes(kind,e.body);need(typeof e.signature==='string'&&/^[A-Za-z0-9_-]{86}$/.test(e.signature));const s=Buffer.from(e.signature,'base64url');need(s.length===64&&s.toString('base64url')===e.signature);live(e.body,now);return {e,signed:sha(Buffer.concat([raw,s]))};}
function matches(plan,kind,e){need(plan.kind===kind&&isDeepStrictEqual(plan.body,e.body));}
function scope(b,kind){return Object.freeze({role:roles[kind],...Object.fromEntries(fields.map(k=>[k,b['actor_'+k]]))});}
function liveScope(value,kind,b,now){const a=exact(value,[...fields,'role','expires_at']);need(a.role===roles[kind]&&epoch(a.expires_at)&&a.expires_at>now&&b.expires_at<=a.expires_at&&fields.every(k=>a[k]===b['actor_'+k]));return a;}
function preparedValue(value,now){const r=exact(snapshot(value),['request','prior_operation_id']),q=exact(r.request,['operation','grant','observation_pair','observed_at','attestation']),kind=q.grant===null?'normal':'execute',op=envelope(kind,q.operation,now);need(epoch(q.observed_at)&&q.observed_at<=now&&now-q.observed_at<=120&&q.observation_pair!==null&&typeof q.observation_pair==='object');need(r.prior_operation_id===null||(kind==='execute'&&uuid(r.prior_operation_id)&&r.prior_operation_id!==op.e.body.operation_id));if(kind==='execute'){const g=envelope('grant',q.grant,now);need(g.e.body.grant_id===op.e.body.grant_id&&g.signed===op.e.body.grant_signed_sha256&&g.e.body.deployment===op.e.body.deployment&&g.e.body.expires_at>=op.e.body.expires_at);}return {record:r,kind,body:op.e.body};}
// store: fixed private writer methods; reader: only current authenticated operation scope.
// `input` and `liveActor` are independently verified owner snapshots, never HTTP body values.
export function createPreparedWorkflow({stageConfig,manifestSha256,writer,reader,clock=()=>Math.floor(Date.now()/1000)}={}){
 need(typeof clock==='function'&&deployment(stageConfig?.deployment));const dep=stageConfig.deployment,prep=createOperationPreparation({stageConfig,manifestSha256,clock});
 const w=exact(writer,['putPlan','putProof','readPlan','readProof']),r=exact(reader,['readPrepared']);need([...Object.values(w),r.readPrepared].every(f=>typeof f==='function'));
 const readPlan=async(id,kind)=>{need(uuid(id));const row=await w.readPlan({id,deployment:dep});need(row!==null);const p=planValue(unpack(row),clock());need(p.kind===kind&&idFor(kind,p.body)===id&&p.body.deployment===dep);return p;};
 const readGrant=async(id)=>{const p=await readPlan(id,'grant');const row=await w.readProof({id,deployment:dep});need(row!==null);const g=envelope('grant',unpack(row),clock());matches(p,'grant',g.e);return g;};
 const putPlan=async(d,a)=>{const p=planValue(d,clock());need(p.body.deployment===dep);liveScope(a,p.kind,p.body,clock());need(await w.putPlan({id:idFor(p.kind,p.body),deployment:dep,kind:p.kind,expires_at:p.body.expires_at,...pack(p)})===true);liveScope(a,p.kind,p.body,clock());live(p.body,clock());return p;};
 return Object.freeze({
  async issueNormal(input,a){return putPlan(prep.prepareNormal(input),a);},
  async issueGrant(input,a){return putPlan(prep.prepareRecoveryGrant(input),a);},
  async recordGrant(input,signed,a){const g=envelope('grant',signed,clock());need(g.e.body.deployment===dep);liveScope(a,'grant',g.e.body,clock());const p=await readPlan(g.e.body.grant_id,'grant');matches(p,'grant',g.e);
   // Reuse the existing full live-snapshot grant verification, including both independent
   // participants and all expiry limits. The generated execution draft is discarded, never issued.
   prep.prepareRecoveryExecution(input,g.e);liveScope(a,'grant',g.e.body,clock());need(await w.putProof({id:g.e.body.grant_id,deployment:dep,kind:'grant',...pack(g.e)})===true);live(g.e.body,clock());return Object.freeze({grant_id:g.e.body.grant_id,stored:true});},
  async issueExecution(input,grantId,a){const g=await readGrant(grantId);return putPlan(prep.prepareRecoveryExecution(input,g.e),a);},
  async recordOperation(input,signed,a){const s=exact(snapshot(signed),['operation','grant','attestation','prior_operation_id']),kind=s.grant===null?'normal':'execute',op=envelope(kind,s.operation,clock());need(op.e.body.deployment===dep);liveScope(a,kind,op.e.body,clock());const p=await readPlan(op.e.body.operation_id,kind);matches(p,kind,op.e);
   if(kind==='execute'){const g=await readGrant(op.e.body.grant_id);need(isDeepStrictEqual(g.e,s.grant)&&g.signed===op.e.body.grant_signed_sha256);}
   const result=preparedValue(prep.seal(input,s),clock());need(isDeepStrictEqual(result.body,p.body));liveScope(a,kind,result.body,clock());need(await w.putProof({id:result.body.operation_id,deployment:dep,kind,...pack(result.record)})===true);live(result.body,clock());return Object.freeze({operation_id:result.body.operation_id,stored:true});},
  async loadPrepared(a,id,liveCredentials){const now=clock(),v=actor(a,now);need(uuid(id));const {expires_at:ignored,...s}=v;const row=await r.readPrepared({id,deployment:dep,scope:s});if(row===null)return null;const x=preparedValue(unpack(row),clock());need(x.body.operation_id===id&&x.body.deployment===dep&&isDeepStrictEqual(scope(x.body,x.kind),s));liveScope(v,x.kind,x.body,clock());return prep.attach(x.record,v,liveCredentials);}
 });
}
