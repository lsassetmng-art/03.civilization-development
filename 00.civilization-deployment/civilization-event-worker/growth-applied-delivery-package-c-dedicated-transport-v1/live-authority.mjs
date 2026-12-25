// Private, request-scoped authority reconstruction. No externally supplied verifier or DB ports in the service entrypoint.
import {types,isDeepStrictEqual} from 'node:util';
import {createPersonaAuthVerifier} from '../civilization-persona-private-binding-service-v1-pg18-compatibility/persona-auth-verifier.mjs';
import {bindVerifiedProof} from '../growth-applied-delivery-package-a-v2/runtime.mjs';
import {createStorageCommandVerifier} from '../growth-applied-delivery-package-c-storage-v2/storage-command.mjs';
import {operationBytes} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
import {prepareReservation} from '../growth-applied-delivery-package-c-global-reservation-v1/reservation.mjs';
const need=x=>{if(!x)throw Error('R37C_C_LIVE_AUTHORITY_DENIED')};
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const exact=(x,ks)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})))};
function snap(x,depth=0,b={n:0,bytes:0}){need(depth<=18&&++b.n<=10000);if(x===null||typeof x==='boolean'||Number.isSafeInteger(x))return x;if(typeof x==='string'){b.bytes+=Buffer.byteLength(x);need(b.bytes<=16*1024*1024);return x}need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype);const ks=Reflect.ownKeys(x);need(ks.length<=128&&ks.every(k=>typeof k==='string'));const a=exact(x,ks);return Object.freeze(Object.fromEntries(ks.map(k=>[k,snap(a[k],depth+1,b)])))}
const partyKeys=['binding_id','civilization_id','persona_user_id','appointment_id','operation_key_sha256'],sessionKeys=[...partyKeys,'civilization_session_id','persona_session_id'],identityKeys=['binding_id','civilization_id','persona_user_id'],actorKeys=[...identityKeys,'civilization_session_id','persona_session_id'],selectorKeys=['deployment','intent_id','world','event_id','wire_sha256'];
const pick=(x,ks)=>Object.fromEntries(ks.map(k=>[k,x[k]])),actor=x=>Object.fromEntries(sessionKeys.map(k=>[k,x['actor_'+k]]));
const roles={consumer:'applied_delivery_consumer',recovery_authorizer:'applied_delivery_recovery_authorizer',recovery_executor:'applied_delivery_recovery_executor'};
const destination={consume_intent:'persona',attest_intent:'persona',write_source_receipt:'civilization',attest_source_receipt:'civilization',write_completion:'persona',attest_completion:'persona'};
const ownSlot={consume_intent:'intent',attest_intent:'intent',write_source_receipt:'source',attest_source_receipt:'source',write_completion:'completion',attest_completion:'completion'};
// Only internal trusted composition may inject its provider; the production constructor below creates the existing HTTPS verifier.
export function bindLiveAuthority({commandConfig,manifestSha256,request,provider,issuer,clock=()=>Math.floor(Date.now()/1000)}={}){
 need(hex(manifestSha256)&&typeof clock==='function'&&typeof commandConfig?.deployment==='string');const verifier=createStorageCommandVerifier(commandConfig),q=exact(snap(request),['operation','grant','observation_pair','observed_at','attestation','credentials']);
 const op=exact(q.operation,['body','signature']),b=op.body,recovery=q.grant!==null;operationBytes(recovery?'execute':'normal',b);if(recovery)operationBytes('grant',exact(q.grant,['body','signature']).body);
 need(b.deployment===commandConfig.deployment&&Object.hasOwn(destination,b.stage));const owner=destination[b.stage],selector=Object.freeze(pick(b,selectorKeys)),stage=b.stage;
 const creds=exact(q.credentials,recovery?['recovery_authorizer','recovery_executor']:['consumer']);for(const c of Object.values(creds)){const v=exact(c,['persona_access_token','civilization_session_ref']);need(typeof v.persona_access_token==='string'&&v.persona_access_token.length>0&&v.persona_access_token.length<=16384&&typeof v.civilization_session_ref==='string'&&v.civilization_session_ref.length>0&&v.civilization_session_ref.length<=16384)}
 const auth=bindVerifiedProof(provider,issuer,clock),seen=new WeakMap();let busy=false;
 async function authorize(ports,at,after=false){need(!busy&&Number.isSafeInteger(at)&&at>0&&at<=clock()&&clock()<b.expires_at);busy=true;try{
  const p=ports.authority.persona,c=ports.authority.civilization;need(await p.requirePin(b.deployment,manifestSha256)===true);
  const original=snap(await p.readApproval(b.approval_id)),reads={intent:snap(await p.read('intent',selector)),source:snap(await c.read('source',selector)),completion:snap(await p.read('completion',selector))};
  const history=stage==='consume_intent'?null:snap(await p.readInitialHistory(selector.intent_id));const previous=seen.get(ports);
  if(after){need(previous&&isDeepStrictEqual(original,previous.original)&&isDeepStrictEqual(history,previous.history));for(const k of Object.keys(reads)){if(k===ownSlot[stage])need(isDeepStrictEqual(reads[k],{selector,state:'unknown',row:null,envelope:null}));else need(isDeepStrictEqual(reads[k],previous.reads[k]))}}
  const consumer=recovery?pick(history.consumer,partyKeys):actor(b),authorizer=recovery?actor(q.grant.body):null,executor=recovery?actor(b):null;
  const active={};for(const [name,party] of Object.entries(recovery?{consumer,recovery_authorizer:authorizer,recovery_executor:executor}:{consumer})){
   if(recovery&&name==='consumer'){const expected=pick(party,identityKeys);need(isDeepStrictEqual(await c.target(expected),expected))}
   else{const cred=creds[name],small=await auth.verifyAccessToken(cred.persona_access_token);need(small.sub===party.persona_user_id&&small.session_id===party.persona_session_id&&small.aal==='aal2');const full=auth.proofFor(small);need(await p.session(full)===party.persona_user_id);const expected=pick(party,actorKeys);need(isDeepStrictEqual(await c.actor(cred.civilization_session_ref,expected),expected));auth.proofFor(small)}
   active[name]=snap(await p.active(b.deployment,manifestSha256,roles[name],party));
  }
  const now=clock();need(now>=at&&now<b.expires_at);const input={selector,reads:after?previous.reads:reads,storedReview:original.storedReview,storedApproval:original.storedApproval,approval_recorded_at:original.approval_recorded_at,observation_pair:q.observation_pair,observed_at:q.observed_at,consumer,history,recovery_authorizer:authorizer,recovery_executor:executor};
  const command=recovery?verifier.recovery(input,q.grant,op,active,manifestSha256,q.attestation,now):verifier.normal(input,op,active,manifestSha256,q.attestation,now),prepared=prepareReservation(command,owner);
  if(after)need(prepared.raw===previous.raw);else{if(previous)need(prepared.raw===previous.raw);seen.set(ports,{original,history,reads,raw:prepared.raw})}
  return command;
 }finally{busy=false}}
 const checked=async(expected,ports,at,after)=>{const cmd=await authorize(ports,at,after);need(isDeepStrictEqual(prepareReservation(cmd,owner).request,expected.request));return cmd};
 return Object.freeze({owner,build:(ports,at)=>authorize(ports,at),precheck:(expected,ports,at)=>checked(expected,ports,at,false),recheck:(expected,ports,at)=>checked(expected,ports,at,true)});
}
export function createLiveAuthority({authConfig,...rest}={}){return bindLiveAuthority({...rest,provider:createPersonaAuthVerifier(authConfig),issuer:authConfig.issuer})}
