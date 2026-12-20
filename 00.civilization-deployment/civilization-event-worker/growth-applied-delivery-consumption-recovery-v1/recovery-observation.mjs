// R37C: read-only target-bound classification of authoritative owner reads.
// A missing attestation is not a missing committed row. No write/execute capability.
import {types} from 'node:util';
import {chainKeys,consumptionBytes,createConsumptionContract} from '../growth-applied-delivery-sealed-contract-v1/consumption-chain.mjs';
import {sha256} from '../growth-applied-delivery-sealed-contract-v1/sealed-observation.mjs';
const need=x=>{if(!x)throw Error('R37C_RECOVERY_OBSERVATION_DENIED')};
const exact=(x,keys)=>{need(x!==null&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===keys.length);return Object.freeze(Object.fromEntries(keys.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d&&d.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})));};
const kinds=['intent','source','completion'];
const versions={intent:'persona-applied-delivery-consumption-intent-v1',source:'civilization-applied-delivery-source-receipt-v1',completion:'persona-applied-delivery-completion-v1'};
const targetKeys=['deployment','intent_id','world','event_id','wire_sha256'];
const common=chainKeys.intent.slice(2,-1);
const uid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const int=x=>Number.isSafeInteger(x)&&x>0;
const same=(a,b,ks)=>ks.every(k=>a[k]===b[k]);
const flags=Object.freeze({terminal:false,clearance:false,dispatch_resume:false,day_close:false,execution_authorized:false});
const absent=Object.freeze({state:'absent',envelope:null});
const states=['unknown','absent','committed_unsigned','committed_signed'];
function selector(x){const s=exact(x,targetKeys);need(typeof s.deployment==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(s.deployment)&&uid(s.intent_id)&&uid(s.event_id)&&s.intent_id!==s.event_id&&['business','game','governance','streaming','system'].includes(s.world)&&hex(s.wire_sha256));return s;}
function slot(kind,input,target,now){const s=exact(input,['selector','state','row','envelope']);need(same(selector(s.selector),target,targetKeys)&&states.includes(s.state));if(s.state==='unknown'||s.state==='absent'){need(s.row===null&&s.envelope===null);return s;}
 const rk=chainKeys[kind].slice(2),row=exact(s.row,rk);need(same(row,target,targetKeys)&&int(row.recorded_at)&&row.recorded_at<=now);
 // Validate row shape/types even before attestation exists; this dummy fingerprint is never emitted or trusted as a key.
 consumptionBytes(kind,{version:versions[kind],signing_key_sha256:'0'.repeat(64),...row});
 if(s.state==='committed_unsigned'){need(s.envelope===null);return Object.freeze({...s,row});}
 const e=exact(s.envelope,['body','signature']),b=exact(e.body,chainKeys[kind]);need(same(b,row,rk)&&b.version===versions[kind]);
 // A signature is authenticated by the pinned chain verifier below, not by this digest.
 need(typeof e.signature==='string'&&/^[A-Za-z0-9_-]{86}$/.test(e.signature));const sig=Buffer.from(e.signature,'base64url');need(sig.length===64&&sig.toString('base64url')===e.signature);
 const digest=sha256(Buffer.concat([consumptionBytes(kind,{...b}),sig]));
 return Object.freeze({...s,row,envelope:Object.freeze({body:b,signature:e.signature}),digest});
}
export function createRecoveryObservationContract(config){
 const cfg=exact(config,['deployment','reviewPublicKey','approvalPublicKey','sourceObservationPublicKey','receiverObservationPublicKey','receiptPublicKey','intentPublicKey','completionPublicKey']);
 const verifier=createConsumptionContract({...cfg});
 return Object.freeze({classify(request,reads,now=Math.floor(Date.now()/1000)){
  const target=selector(request);need(target.deployment===cfg.deployment&&int(now));const inputs=exact(reads,kinds);const slots=kinds.map(k=>slot(k,inputs[k],target,now));
  // Known rows must refer to the same immutable candidate, even if one read failed.
  const known=slots.filter(s=>s.row!==null);need(known.every(s=>same(s.row,known[0].row,common)));
  const [i,s,p]=slots;
  if(i.state==='absent')need(s.row===null&&p.row===null);
  if(s.state==='absent')need(p.row===null);
  if(i.state==='committed_unsigned')need(s.row===null&&p.row===null);
  if(s.state==='committed_unsigned')need(p.row===null);
  if(i.digest&&s.row)need(s.row.intent_signed_sha256===i.digest&&s.row.recorded_at>=i.row.recorded_at);
  if(i.digest&&p.row)need(p.row.intent_signed_sha256===i.digest&&p.row.recorded_at>=i.row.recorded_at);
  if(s.digest&&p.row)need(p.row.source_receipt_signed_sha256===s.digest&&p.row.recorded_at>=s.row.recorded_at);
  // The legacy verifier authenticates only a contiguous signed prefix. Never return its absent classification for unsigned rows.
  const prefix={intent:absent,source:absent,completion:absent};
  for(let n=0;n<kinds.length;n++){if(slots[n].state!=='committed_signed')break;prefix[kinds[n]]={state:'present',envelope:{body:{...slots[n].envelope.body},signature:slots[n].envelope.signature}};}
  const verified=verifier.verifyObservedChain(prefix,now);
  const summary=Object.freeze(Object.fromEntries(kinds.map((k,n)=>[k,slots[n].state])));
  if(slots.some(t=>t.state==='unknown'))return Object.freeze({state:'unknown_hold',target,observed:summary,...flags});
  // With no unknown read, every committed signed row must be in the verified prefix.
  need(kinds.every((k,n)=>slots[n].state!=='committed_signed'||prefix[k].state==='present'));
  const unsigned=kinds.find((k,n)=>slots[n].state==='committed_unsigned');
  if(unsigned)return Object.freeze({state:`${unsigned}_committed_unsigned_hold`,target,observed:summary,...flags});
  return Object.freeze({...verified,target,observed:summary,...flags});
 }});
}
