// Server-only composition boundary. No HTTP listener, no credential source fallback.
import {createHash} from 'node:crypto';
import {types} from 'node:util';
import {operationBytes} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
import {presentExecutionResult} from './result-presentation.mjs';
import {uuid,digest,paths} from './wire.mjs';
const deny=()=>{throw Error('R37E_STAGE_BOUNDARY_DENIED')};
const need=x=>{if(!x)deny()};
const flags=Object.freeze({execution_authorized:false,retry_allowed:false,release:false});
const json=(x,status=200)=>new Response(JSON.stringify(x),{status,headers:{'content-type':'application/json; charset=utf-8','cache-control':'no-store, private','referrer-policy':'no-referrer','x-content-type-options':'nosniff','cross-origin-resource-policy':'same-origin','content-security-policy':"default-src 'none'; frame-ancestors 'none'"}});
const error=(code,status)=>json({error:code,...flags},status);
const exact=(x,keys)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===keys.length);return Object.freeze(Object.fromEntries(keys.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})));};
const sha=x=>createHash('sha256').update(x).digest('hex');
const positive=x=>Number.isSafeInteger(x)&&x>0;
const identityKeys=['binding_id','civilization_id','persona_user_id','civilization_session_id','persona_session_id','appointment_id','operation_key_sha256'];
export function actor(input,at){const a=exact(input,[...identityKeys,'role','expires_at']);need(identityKeys.filter(k=>k.endsWith('_id')&&k!=='civilization_id').every(k=>uuid(a[k]))&&typeof a.civilization_id==='string'&&a.civilization_id.length>0&&Buffer.byteLength(a.civilization_id)<=256&&digest(a.operation_key_sha256)&&['applied_delivery_consumer','applied_delivery_recovery_executor'].includes(a.role)&&positive(a.expires_at)&&a.expires_at>at);return a;}
// Same data-only shape as existing live-authority snap; reject accessors/proxies, bound size.
function snapshot(x,depth=0,b={n:0,bytes:0}){need(depth<=18&&++b.n<=10000);if(x===null||typeof x==='boolean'||Number.isSafeInteger(x))return x;if(typeof x==='string'){b.bytes+=Buffer.byteLength(x);need(b.bytes<=16*1024*1024);return x;}need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype);const keys=Reflect.ownKeys(x);need(keys.length<=128&&keys.every(k=>typeof k==='string'&&!['__proto__','constructor','prototype'].includes(k)));const v=exact(x,keys);return Object.freeze(Object.fromEntries(keys.sort().map(k=>[k,snapshot(v[k],depth+1,b)])));}
function signatureBytes(s){need(typeof s==='string'&&/^[A-Za-z0-9_-]{86}$/.test(s));const raw=Buffer.from(s,'base64url');need(raw.length===64&&raw.toString('base64url')===s);return raw;}
const credentials=c=>{const v=exact(c,['persona_access_token','civilization_session_ref']);need(Object.values(v).every(x=>typeof x==='string'&&x.length>0&&x.length<=16384));return v;};
export function packet(input,a,id,deployment,at){
 const p=exact(snapshot(input),['request','prior_operation_id']);
 const q=exact(p.request,['operation','grant','observation_pair','observed_at','attestation','credentials']);
 const o=exact(q.operation,['body','signature']),b=o.body,recovery=q.grant!==null,kind=recovery?'execute':'normal';
 const opRaw=operationBytes(kind,b),opSig=signatureBytes(o.signature);
 need(b.operation_id===id&&b.deployment===deployment&&b.issued_at<=at&&at<b.expires_at&&a.expires_at>at&&identityKeys.every(k=>b['actor_'+k]===a[k])&&a.role===(recovery?'applied_delivery_recovery_executor':'applied_delivery_consumer'));
 const c=exact(q.credentials,recovery?['recovery_authorizer','recovery_executor']:['consumer']);for(const v of Object.values(c))credentials(v);
 need(positive(q.observed_at)&&q.observed_at<=at&&at-q.observed_at<=120&&q.observation_pair&&typeof q.observation_pair==='object');
 need(p.prior_operation_id===null||(recovery&&uuid(p.prior_operation_id)&&p.prior_operation_id!==id));
 if(recovery){const g=exact(q.grant,['body','signature']);const gb=g.body,raw=operationBytes('grant',gb),sig=signatureBytes(g.signature);need(gb.deployment===deployment&&gb.grant_id===b.grant_id&&sha(Buffer.concat([raw,sig]))===b.grant_signed_sha256&&gb.issued_at<=b.issued_at&&b.expires_at<=gb.expires_at&&identityKeys.filter(k=>!k.endsWith('session_id')).every(k=>gb['executor_'+k]===a[k]&&gb['actor_'+k]!==a[k])&&gb.actor_civilization_session_id!==a.civilization_session_id&&gb.actor_persona_session_id!==a.persona_session_id);for(const k of ['intent_id','event_id','world','stage','wire_sha256','approval_id','reobservation_sha256'])need(gb[k]===b[k]);need(c.recovery_authorizer.persona_access_token!==c.recovery_executor.persona_access_token&&c.recovery_authorizer.civilization_session_ref!==c.recovery_executor.civilization_session_ref);}
 // Digest binds all prepared proof data, never credentials. Actual signature/key/authority validation remains in D.
 const {credentials:ignored,...proof}=q;
 const fingerprint=sha(Buffer.from('r37e-stage-preview-v1\0'+JSON.stringify(snapshot({request:proof,prior_operation_id:p.prior_operation_id,operation_signed_sha256:sha(Buffer.concat([opRaw,opSig]))}))));
 const preview=Object.freeze({operation_id:id,intent_id:b.intent_id,event_id:b.event_id,world:b.world,stage:b.stage,mode:recovery?'recovery':'normal',expires_at:b.expires_at,preview_sha256:fingerprint,...flags});
 return {request:q,prior:p.prior_operation_id,preview};
}
async function boundedBody(req,keys){
 const length=req.headers.get('content-length');if(length!==null)need(/^[0-9]+$/.test(length)&&Number(length)<=1024);
 need(req.body!==null);const reader=req.body.getReader();let bytes=0;const parts=[];let done=false;
 try{while(true){const r=await reader.read();if(r.done){done=true;break;}bytes+=r.value.byteLength;need(bytes<=1024);parts.push(Buffer.from(r.value));}need(length===null||Number(length)===bytes);return exact(JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(Buffer.concat(parts))),keys);}finally{if(!done)void reader.cancel().catch(()=>{});reader.releaseLock();}
}
// Required private ports, provided by a trusted deployment composition only:
// authenticate(req) -> live dual-session/MFA/appointment identity (or null), not browser body.
// peek(actor,id) -> authenticated and independently prepared signed packet or null; no writes.
// take(actor,id,digest) -> atomic durable one-time claim of THAT exact packet, or null;
//   MUST check current authority and digest before claiming; failure/unknown never return packet.
// execute(request,prior) -> existing D createServiceStageRuntime.execute; no retry.
// This module cannot mount routes or supply fake ports. Read/claim authorization and durable claim
// storage are required integration gates. A portal operator/HMAC cookie alone is insufficient.
export function createStageHttpBoundary({origin,deployment,authenticate,peek,take,execute,clock=()=>Math.floor(Date.now()/1000)}={}){
 const url=new URL(origin);need(url.origin===origin&&url.protocol==='https:'&&!url.username&&!url.password&&typeof deployment==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(deployment)&&[authenticate,peek,take,execute,clock].every(x=>typeof x==='function'));
 return async function handle(req){
  let which;try{const u=new URL(req.url);need(!u.search&&!u.hash);which=u.pathname===paths.preview?'preview':u.pathname===paths.submit?'submit':null;}catch{return error('INVALID_REQUEST',400);}
  if(!which)return error('NOT_FOUND',404);
  if(req.method!=='POST')return error('METHOD_NOT_ALLOWED',405);
  if(req.headers.get('origin')!==origin||!['same-origin',null].includes(req.headers.get('sec-fetch-site'))||req.headers.get('x-r37-intent')!=='stage-v1'||!/^application\/json(?:\s*;\s*charset=utf-8)?$/i.test(req.headers.get('content-type')??''))return error('REQUEST_DENIED',403);
  let body;try{body=await boundedBody(req,which==='preview'?['operation_id']:['operation_id','preview_sha256']);need(uuid(body.operation_id)&&(which==='preview'||digest(body.preview_sha256)));}catch{return error('INVALID_REQUEST',400);}
  let a;try{const t=clock();need(positive(t));const auth=await authenticate(req);if(auth===null)return error('UNAUTHENTICATED',401);a=actor(auth,t);}catch{return error('AUTHORITY_UNAVAILABLE',403);}
  let p;try{const raw=await peek(a,body.operation_id);if(raw===null)return error('OPERATION_UNAVAILABLE',403);p=packet(raw,a,body.operation_id,deployment,clock());}catch{return error('OPERATION_UNAVAILABLE',403);}
  if(which==='preview')return json(p.preview);
  if(p.preview.preview_sha256!==body.preview_sha256)return error('PREVIEW_CHANGED',409);
  // Claim is irreversible. Any exception from here on has ambiguous state. Never call take or execute again.
  try{const raw=await take(a,body.operation_id,body.preview_sha256);if(raw===null)return error('OPERATION_UNAVAILABLE',403);const claimed=packet(raw,a,body.operation_id,deployment,clock());need(claimed.preview.preview_sha256===body.preview_sha256);return json(presentExecutionResult(await execute(claimed.request,claimed.prior)));}catch{return json(presentExecutionResult(null));}
 };
}
