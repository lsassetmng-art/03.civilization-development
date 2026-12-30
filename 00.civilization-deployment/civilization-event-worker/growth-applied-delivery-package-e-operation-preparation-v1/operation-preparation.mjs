// Owner-side canonical signing preparation; never mounted as a browser route.
// No private keys, credential acquisition, DB write, dispatch or automatic signing.
import {randomUUID,createHash} from 'node:crypto';
import {types,isDeepStrictEqual} from 'node:util';
import {createStageContract} from '../growth-applied-delivery-package-c-stage-contract-v1/stage-contract.mjs';
import {createStorageCommandVerifier} from '../growth-applied-delivery-package-c-storage-v2/storage-command.mjs';
import {verifyActiveExecutionKey} from '../growth-applied-delivery-package-b-key-boundary-v1/key-boundary.mjs';
import {verifyRecoveryGrantWithActiveReads} from '../growth-applied-delivery-package-b-v1/execution-read.mjs';
import {operationBytes} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
import {actor,packet} from '../growth-applied-delivery-package-e-stage-http-v2/stage-http.mjs';
const need=v=>{if(!v)throw Error('R37E_OPERATION_PREPARATION_DENIED')};
const epoch=x=>Number.isSafeInteger(x)&&x>0;
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const uuid=x=>typeof x==='string'&&/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const sha=x=>createHash('sha256').update(x).digest('hex');
const roleFields=['binding_id','civilization_id','persona_user_id','appointment_id','operation_key_sha256'];
const sessionFields=[...roleFields,'civilization_session_id','persona_session_id'];
const configFields=['deployment','reviewPublicKey','approvalPublicKey','sourceObservationPublicKey','receiverObservationPublicKey','receiptPublicKey','intentPublicKey','completionPublicKey'];
const versions=Object.freeze({normal:'persona-applied-delivery-consume-operation-v1',grant:'persona-applied-delivery-recovery-grant-v1',execute:'persona-applied-delivery-recovery-operation-v1'});
function exact(x,keys){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===keys.length);return Object.freeze(Object.fromEntries(keys.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})));}
function copy(x,depth=0,b={n:0,bytes:0}){need(depth<=18&&++b.n<=10000);if(x===null||typeof x==='boolean'||Number.isSafeInteger(x))return x;if(typeof x==='string'){b.bytes+=Buffer.byteLength(x);need(b.bytes<=16*1024*1024);return x;}need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype);const k=Reflect.ownKeys(x);need(k.length<=128&&k.every(v=>typeof v==='string'&&!['__proto__','constructor','prototype'].includes(v)));const a=exact(x,k);return Object.freeze(Object.fromEntries(k.map(v=>[v,copy(a[v],depth+1,b)])));}
const pref=(n,x,fields)=>Object.fromEntries(fields.map(k=>[n+'_'+k,x[k]]));
const signedDigest=(kind,e)=>sha(Buffer.concat([operationBytes(kind,e.body),Buffer.from(e.signature,'base64url')]));
const flags=Object.freeze({execution_authorized:false,retry_allowed:false,release:false});
// Inputs are snapshots from the independently authenticated owner readers. The caller
// must obtain fresh session/role/pin/stop evidence under the existing owner protocol.
export function createOperationPreparation({stageConfig,manifestSha256,clock=()=>Math.floor(Date.now()/1000)}={}){
 const config=exact(stageConfig,configFields);need(hex(manifestSha256)&&typeof clock==='function');
 const contract=createStageContract(config),storage=createStorageCommandVerifier(config);
 function context(value,recovery,now){
  need(epoch(now));const a=exact(copy(value),['context','activeReads','sessionExpires']);
  const expected=recovery?contract.expectedRecovery(a.context,now):contract.expectedNormal(a.context,now);
  const parties=expected.parties;for(const k of roleFields)need(new Set(Object.values(parties).map(p=>p[k])).size===Object.keys(parties).length);
  const names=recovery?['consumer','recovery_authorizer','recovery_executor']:['consumer'];
  const sessions=recovery?['recovery_authorizer','recovery_executor']:['consumer'];
  const reads=exact(a.activeReads,names),exp=exact(a.sessionExpires,sessions);
  for(const k of sessionFields.slice(-2))need(new Set(sessions.map(n=>parties[n][k])).size===sessions.length);
  const limits=[now+120,expected.observed_at+120,a.context.observation_pair.source.body.expires_at,a.context.observation_pair.receiver.body.expires_at];
  if(!recovery)limits.push(expected.approval_expires_at);
  for(const n of names){const p=parties[n],r=exact(reads[n],['appointment_id','key']);need(r.appointment_id===p.appointment_id);verifyActiveExecutionKey(r.key,{deployment:config.deployment,role_code:'applied_delivery_'+n,binding_id:p.binding_id,civilization_id:p.civilization_id,persona_user_id:p.persona_user_id,spki_sha256:p.operation_key_sha256},now);limits.push(r.key.binding.valid_until_epoch);}
  for(const n of sessions)limits.push(exp[n]);need(limits.every(epoch));const until=Math.min(...limits);need(until>now);
  return {a,expected,parties,until};
 }
 function draft(kind,c,now,grant=null){
  const p=c.parties[kind==='normal'?'consumer':kind==='grant'?'recovery_authorizer':'recovery_executor'];
  const body=Object.freeze({version:versions[kind],...(kind==='grant'?{grant_id:randomUUID()}:{operation_id:randomUUID()}),...(kind==='execute'?{grant_id:grant.body.grant_id,grant_signed_sha256:signedDigest('grant',grant)}:{}),signing_key_sha256:p.operation_key_sha256,...c.expected.target,...pref('actor',p,sessionFields),...(kind==='grant'?pref('executor',c.parties.recovery_executor,roleFields):{}),issued_at:now,expires_at:Math.min(c.until,grant?.body.expires_at??c.until)});
  const raw=operationBytes(kind,body);return Object.freeze({kind,body,canonical_bytes_hex:raw.toString('hex'),canonical_sha256:sha(raw),...flags});
 }
 function checkedGrant(c,g,now){const grant=exact(copy(g),['body','signature']);const result=verifyRecoveryGrantWithActiveReads(grant,c.expected,c.a.activeReads,now);need(result.body.expires_at<=c.until);return grant;}
 return Object.freeze({
  prepareNormal(input){const now=clock(),c=context(input,false,now);return draft('normal',c,now);},
  prepareRecoveryGrant(input){const now=clock(),c=context(input,true,now);return draft('grant',c,now);},
  prepareRecoveryExecution(input,signedGrant){const now=clock(),c=context(input,true,now);return draft('execute',c,now,checkedGrant(c,signedGrant,now));},
  // Called after independent signature confirmation with fresh owner reads; no secrets in record.
  seal(input,signed){
   const now=clock(),v=exact(copy(signed),['operation','grant','attestation','prior_operation_id']);
   const recovery=v.grant!==null,c=context(input,recovery,now),op=exact(v.operation,['body','signature']);
   need(op.body.expires_at<=c.until&&(!recovery||checkedGrant(c,v.grant,now)));
   need(v.prior_operation_id===null||(recovery&&uuid(v.prior_operation_id)&&v.prior_operation_id!==op.body.operation_id));
   const q=c.a.context,verified=recovery?storage.recovery(q,v.grant,op,c.a.activeReads,manifestSha256,v.attestation,now):storage.normal(q,op,c.a.activeReads,manifestSha256,v.attestation,now);
   need(verified.proof.operation.body.operation_id===op.body.operation_id&&verified.proof.expires_at===op.body.expires_at);
   return copy({request:{operation:op,grant:v.grant,observation_pair:q.observation_pair,observed_at:q.observed_at,attestation:v.attestation},prior_operation_id:v.prior_operation_id});
  },
  // Only server-side current credentials; E/D must perform fresh independent preflight.
  attach(record,liveActor,liveCredentials){const now=clock(),r=exact(copy(record),['request','prior_operation_id']),q=exact(r.request,['operation','grant','observation_pair','observed_at','attestation']);const a=actor(copy(liveActor),now),d=packet({request:{...q,credentials:copy(liveCredentials)},prior_operation_id:r.prior_operation_id},a,q.operation.body.operation_id,config.deployment,now);need(isDeepStrictEqual(d.request.operation,q.operation));return Object.freeze({request:d.request,prior_operation_id:d.prior});}
 });
}
