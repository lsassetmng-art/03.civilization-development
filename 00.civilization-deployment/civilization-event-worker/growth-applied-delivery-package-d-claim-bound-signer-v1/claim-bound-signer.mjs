// Private, fixed-purpose permit signer. Never accepts caller-controlled bytes or private keys per request.
import {createHash,createPublicKey,sign,verify,KeyObject} from 'node:crypto';
import {types} from 'node:util';
import {fenceBytes,permitKeys} from '../growth-applied-delivery-package-c-destination-fence-v1/fence.mjs';
const denied=()=>{throw Error('R37D_SIGNER_DENIED')};
const need=x=>{if(!x)denied()};
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const uid=x=>typeof x==='string'&&/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const dep=x=>typeof x==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(x);
const positive=x=>Number.isSafeInteger(x)&&x>0;
const sha=x=>createHash('sha256').update(x).digest('hex');
const exact=(x,keys)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===keys.length);return Object.freeze(Object.fromEntries(keys.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})))};
export function signerRequest(input){const q=exact(input,['operation_id','canonical_sha256']);need(uid(q.operation_id)&&hex(q.canonical_sha256));return q}
function config(input){const c=exact(input,['deployment','destination','permit_public_key_base64']);need(dep(c.deployment)&&['persona','civilization'].includes(c.destination)&&typeof c.permit_public_key_base64==='string');const der=Buffer.from(c.permit_public_key_base64,'base64');need(der.length===44&&der.toString('base64')===c.permit_public_key_base64&&der.subarray(0,12).toString('hex')==='302a300506032b6570032100');return {...c,der,fp:sha(der),publicKey:createPublicKey({key:der,type:'spki',format:'der'})}}
// admit is a trusted dedicated database port. It MUST durably insert a unique admission,
// commit, and independently read it back before returning COMMITTED. No caller supplies the body.
export function createClaimBoundSigner({trustedConfig,privateKey,admit,clock=()=>Math.floor(Date.now()/1000)}={}){
 const c=config(trustedConfig);need(privateKey instanceof KeyObject&&privateKey.type==='private'&&privateKey.asymmetricKeyType==='ed25519'&&createPublicKey(privateKey).export({format:'der',type:'spki'}).equals(c.der)&&typeof admit==='function'&&typeof clock==='function');
 return Object.freeze({async issue(input){const q=signerRequest(input);const r=exact(await admit(q),['status','body','canonical_sha256']);need(r.status==='COMMITTED'&&r.canonical_sha256===q.canonical_sha256);const b=exact(r.body,permitKeys),raw=fenceBytes('permit',b),at=clock();need(positive(at)&&b.deployment===c.deployment&&b.destination===c.destination&&b.signing_key_sha256===c.fp&&b.operation_id===q.operation_id&&sha(raw)===q.canonical_sha256&&b.issued_at<=at&&at<b.expires_at);const signature=sign(null,raw,privateKey).toString('base64url');need(clock()<b.expires_at);return Object.freeze({operation_id:q.operation_id,canonical_sha256:q.canonical_sha256,signature});}});
}
// Adapter lives with the existing issuer, not with the signing key. Reconstruct the selector from
// its own exact canonical bytes, then verify the returned signature before it can enter the old ledger.
export function createClaimBoundSigningPort({trustedConfig,requestSignature}={}){
 const c=config(trustedConfig);need(typeof requestSignature==='function');const prefix=Buffer.from('r37c-c-destination-permit-v1\0');
 return async raw=>{need(Buffer.isBuffer(raw)&&raw.length>prefix.length&&raw.length<=16384&&raw.subarray(0,prefix.length).equals(prefix));const v=JSON.parse(raw.subarray(prefix.length).toString('utf8'));need(Array.isArray(v)&&v.length===permitKeys.length);const b=Object.fromEntries(permitKeys.map((k,i)=>[k,v[i]]));need(fenceBytes('permit',b).equals(raw)&&b.deployment===c.deployment&&b.destination===c.destination&&b.signing_key_sha256===c.fp);const q=signerRequest({operation_id:b.operation_id,canonical_sha256:sha(raw)}),r=exact(await requestSignature(q),['operation_id','canonical_sha256','signature']);need(r.operation_id===q.operation_id&&r.canonical_sha256===q.canonical_sha256&&typeof r.signature==='string'&&/^[A-Za-z0-9_-]{86}$/.test(r.signature));const sig=Buffer.from(r.signature,'base64url');need(sig.length===64&&sig.toString('base64url')===r.signature&&verify(null,raw,c.publicKey,sig));return r.signature;};
}
