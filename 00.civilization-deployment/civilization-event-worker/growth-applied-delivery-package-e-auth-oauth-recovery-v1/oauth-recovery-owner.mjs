// Private composition only. Scope is derived by the trusted caller, never from browser JSON.
// A future HTTP owner must recover the identical scope from durable flow state on callback.
import {createHash,randomBytes,randomUUID} from 'node:crypto';
import {types} from 'node:util';
import {createOAuthRecoveryProofAuth} from '../growth-applied-delivery-package-e-auth-fresh-proof-v1/provider-auth-v2.mjs';
const need=v=>{if(!v)throw Error('AUTH_OAUTH_RECOVERY_HOLD')};
const hex=v=>typeof v==='string'&&/^[a-f0-9]{64}$/.test(v);
const exact=(v,ks)=>{need(v&&typeof v==='object'&&!types.isProxy(v)&&Object.getPrototypeOf(v)===Object.prototype&&Reflect.ownKeys(v).length===ks.length);return Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(v,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return[k,d.value]}))};
const status=s=>Object.freeze({status:s});
function scope(value){const v=exact(value,['browserBinding','purpose','epoch','attempt']);need(hex(v.browserBinding)&&['account','signup'].includes(v.purpose)&&((v.purpose==='account'&&v.epoch===null&&v.attempt===null)||(hex(v.epoch)&&hex(v.attempt))));const binding=createHash('sha256').update(JSON.stringify(['civilization-oauth-recovery-target-v1',v.browserBinding,v.purpose,v.epoch,v.attempt])).digest('hex');return {...v,binding}}
export function createOAuthRecoveryOwner({config,flowStore,fetcher,clock,approval}){
 need(typeof approval?.approve==='function');const auth=createOAuthRecoveryProofAuth({config,flowStore,fetcher,clock});
 return Object.freeze({async start(trustedScope,provider){const v=scope(trustedScope);return auth.start({provider,browser_binding:v.binding,previous_token:null})},async authorize(trustedScope,input){let v,x;try{v=scope(trustedScope);x=exact(input,['provider','state','code'])}catch{return status('denied')}
  try{const p=await auth.finish({...x,browser_binding:v.binding,previous_token:null});const approvalHash=randomBytes(32).toString('hex');const ok=await approval.approve({provider:p.provider,subjectHash:p.subject_hash,evidenceHash:p.proof_sha256,approvalHash,verifiedAt:p.verified_at,purpose:v.purpose,epoch:v.epoch,attempt:v.attempt});return ok===true?Object.freeze({status:'approved',approvalHash}):status(ok===false?'denied':'unknown')}catch{return status('unknown')}
 }});
}
export function createOAuthRecoveryExecutor({consume}){need(typeof consume?.consume==='function');return Object.freeze({async execute(input){let v;try{v=exact(input,['status','approvalHash']);need(v.status==='approved'&&hex(v.approvalHash))}catch{return status('denied')}try{const r=await consume.consume({approvalHash:v.approvalHash,correlation:randomUUID()});return status(['recovered','registered','denied'].includes(r)?r:'unknown')}catch{return status('unknown')}}})}
