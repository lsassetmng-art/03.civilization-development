// Signed enrollment/revocation byte contract; no DB or live authorization.
import {createHash,createPublicKey,verify} from 'node:crypto';
import {types} from 'node:util';
import {fingerprint} from '../growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {newRoles} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
const need=(v,c)=>{if(!v)throw Error('R37C_ENROLLMENT_'+c)};
const words=s=>Object.freeze(s.split(' '));
const sha=b=>createHash('sha256').update(b).digest('hex');
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const uid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const dep=x=>typeof x==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(x);
const text=x=>typeof x==='string'&&Buffer.byteLength(x)>0&&Buffer.byteLength(x)<=256&&x===x.trim()&&!/[\u0000-\u001f\u007f\ud800-\udfff]/u.test(x);
const epoch=x=>Number.isSafeInteger(x)&&x>0;
function exact(x,keys){need(x!==null&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===keys.length,'SHAPE');return Object.freeze(Object.fromEntries(keys.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d&&d.enumerable&&Object.hasOwn(d,'value'),'SHAPE');return [k,d.value]})));}
export const versions=Object.freeze({enrollment:'persona-r37c-key-enrollment-v1',possession:'persona-r37c-key-possession-v1',revocation:'persona-r37c-key-revocation-v1'});
const subject=words('deployment key_binding_id signing_key_id spki_sha256 purpose role_code binding_id civilization_id persona_user_id');
const validity=words('valid_from_epoch valid_until_epoch');
const rootFields=words('root_version root_fingerprint issued_at expires_at');
const expectedEnrollment=Object.freeze([...subject,...validity,'enrollment_id','management_operation_id']);
const expectedRevocation=Object.freeze([...subject,'enrollment_evidence_sha256','revocation_id','management_operation_id','reason']);
export const fields=Object.freeze({enrollment:Object.freeze(['version',...expectedEnrollment,...rootFields]),possession:Object.freeze(['version',...subject,'enrollment_id','enrollment_signed_sha256']),revocation:Object.freeze(['version',...expectedRevocation,...rootFields])});
const pick=(b,ks)=>Object.fromEntries(ks.map(k=>[k,b[k]]));
function equal(a,b,ks){need(ks.every(k=>a[k]===b[k]),'CONTEXT');}
function key(s){need(typeof s==='string'&&/^[A-Za-z0-9+/]{59}=$/.test(s),'PUBLIC_KEY');const d=Buffer.from(s,'base64');need(d.length===44&&d.toString('base64')===s,'PUBLIC_KEY');let k;try{k=createPublicKey({key:d,format:'der',type:'spki'});}catch{throw Error('R37C_ENROLLMENT_PUBLIC_KEY')}need(k.asymmetricKeyType==='ed25519'&&k.export({format:'der',type:'spki'}).equals(d),'PUBLIC_KEY');return k;}
function body(kind,input){need(typeof kind==='string'&&Object.hasOwn(fields,kind),'DOMAIN');const b=exact(input,fields[kind]);need(b.version===versions[kind]&&dep(b.deployment),'DOMAIN');need(uid(b.key_binding_id)&&typeof b.signing_key_id==='string'&&b.signing_key_id.startsWith('r37c-v4:')&&uid(b.signing_key_id.slice(8))&&hex(b.spki_sha256),'KEY_ID');need(uid(b.binding_id)&&text(b.civilization_id)&&uid(b.persona_user_id),'IDENTITY');need((b.purpose==='appointment_management'&&b.role_code==='appointment_admin')||(b.purpose==='execution_operation'&&newRoles.includes(b.role_code)),'PURPOSE');
 if(kind==='possession'){need(uid(b.enrollment_id)&&hex(b.enrollment_signed_sha256),'PROOF_LINK');return b;}
 need(epoch(b.root_version)&&hex(b.root_fingerprint)&&b.root_fingerprint!==b.spki_sha256,'ROOT');need(epoch(b.issued_at)&&epoch(b.expires_at)&&b.expires_at>b.issued_at&&b.expires_at-b.issued_at<=120,'TIME');
 const id=kind==='enrollment'?b.enrollment_id:b.revocation_id;need(uid(id)&&uid(b.management_operation_id)&&new Set([id,b.management_operation_id,b.key_binding_id]).size===3,'OPERATION_ID');
 if(kind==='enrollment')need(epoch(b.valid_from_epoch)&&epoch(b.valid_until_epoch)&&b.valid_until_epoch>b.valid_from_epoch,'VALIDITY');else need(hex(b.enrollment_evidence_sha256)&&text(b.reason),'REVOCATION');return b;
}
export function signedBytes(kind,input){const b=body(kind,input);return Buffer.concat([Buffer.from(versions[kind]+'\0','utf8'),Buffer.from(JSON.stringify(fields[kind].map(k=>b[k])),'utf8')]);}
function signature(kind,input,publicKey){const e=exact(input,['body','signature']);const b=body(kind,e.body);const s=e.signature;need(typeof s==='string'&&/^[A-Za-z0-9_-]{86}$/.test(s),'SIGNATURE');const sig=Buffer.from(s,'base64url'),raw=signedBytes(kind,b);need(sig.length===64&&sig.toString('base64url')===s&&verify(null,raw,publicKey,sig),'SIGNATURE');return Object.freeze({body:b,canonical_bytes_hex:raw.toString('hex'),signature_hex:sig.toString('hex'),signed_sha256:sha(Buffer.concat([raw,sig]))});}
function root(config){const c=exact(config,['deployment','root_version','root_fingerprint','public_key_base64','active']);need(c.active===true&&dep(c.deployment)&&epoch(c.root_version)&&hex(c.root_fingerprint),'ROOT');const k=key(c.public_key_base64);need(fingerprint(k)===c.root_fingerprint,'ROOT');return {c,k};}
function authority(kind,envelope,expected,config,now){const {c,k}=root(config),r=signature(kind,envelope,k),b=r.body;need(epoch(now)&&b.issued_at<=now&&now<b.expires_at,'TIME');equal(b,c,['deployment','root_version','root_fingerprint']);const ks=kind==='enrollment'?expectedEnrollment:expectedRevocation;equal(b,exact(expected,ks),ks);return r;}
// Both expected and root config MUST be independently obtained from trusted control-plane sources.
// Caller must still check current MFA, owner binding, root revocation, replay, historical evidence and commit locks.
export function verifyEnrollment(envelope,proof,subjectPublicKeyBase64,expected,config,now){const e=authority('enrollment',envelope,expected,config,now),b=e.body;need(b.valid_from_epoch<=now&&now<b.valid_until_epoch,'VALIDITY');const k=key(subjectPublicKeyBase64);need(fingerprint(k)===b.spki_sha256,'PUBLIC_KEY');const p=signature('possession',proof,k);equal(p.body,b,[...subject,'enrollment_id']);need(p.body.enrollment_signed_sha256===e.signed_sha256,'PROOF_LINK');const digest=sha(Buffer.concat([Buffer.from('persona-r37c-key-enrollment-evidence-v1\0'),Buffer.from(e.signed_sha256,'hex'),Buffer.from(p.signed_sha256,'hex')]));return Object.freeze({enrollment:e,possession:p,binding:Object.freeze({...pick(b,[...subject,...validity]),enrollment_evidence_sha256:digest}),enrollment_evidence_sha256:digest});}
export function verifyRevocation(envelope,expected,config,now){return authority('revocation',envelope,expected,config,now);}
