// Owner-read verification only. Not an enrollment authority, DB adapter or execution grant.
import {createPublicKey} from 'node:crypto';
import {types} from 'node:util';
import {fingerprint} from '../growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {appointmentBytes} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
const deny=()=>Error('R37C_KEY_BINDING_DENIED');
const need=x=>{if(!x)throw deny()};
const fields=s=>s.split(' ');
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const uuid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const id=x=>typeof x==='string'&&Buffer.byteLength(x)>0&&Buffer.byteLength(x)<=256&&x===x.trim()&&!/[\u0000-\u001f\u007f\ud800-\udfff]/u.test(x);
const epoch=x=>Number.isSafeInteger(x)&&x>0;
function exact(x,keys){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===keys.length);return Object.freeze(Object.fromEntries(keys.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d&&d.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})));}
const registryKeys=fields('signing_key_id alg public_key_base64 is_enabled is_active is_revoked revoked_at');
const bindingKeys=fields('key_binding_id signing_key_id spki_sha256 deployment purpose role_code binding_id civilization_id persona_user_id enrollment_evidence_sha256 valid_from_epoch valid_until_epoch');
const ownerKeys=fields('registry binding binding_revocation_exists registry_revocation_exists');
function publicKey(s){
 // V4 enrollment requires canonical Ed25519 SPKI DER in standard base64; no legacy raw-key guessing.
 need(typeof s==='string'&&/^[A-Za-z0-9+/]{59}=$/.test(s));
 const d=Buffer.from(s,'base64');need(d.length===44&&d.toString('base64')===s);
 let k;try{k=createPublicKey({key:d,format:'der',type:'spki'});}catch{throw deny()}
 need(k.asymmetricKeyType==='ed25519'&&k.export({format:'der',type:'spki'}).equals(d));return k;
}
function verifyRow(input,expected,now){
 const x=exact(input,ownerKeys),r=exact(x.registry,registryKeys),b=exact(x.binding,bindingKeys);
 need(x.binding_revocation_exists===false&&x.registry_revocation_exists===false);
 need(id(r.signing_key_id)&&r.alg==='ed25519'&&r.is_enabled===true&&r.is_active===true&&r.is_revoked===false&&r.revoked_at===null);
 need(uuid(b.key_binding_id)&&b.signing_key_id===r.signing_key_id&&hex(b.spki_sha256)&&hex(b.enrollment_evidence_sha256));
 need(epoch(b.valid_from_epoch)&&epoch(b.valid_until_epoch)&&b.valid_from_epoch<=now&&now<b.valid_until_epoch);
 for(const [k,v] of Object.entries(expected))need(b[k]===v);
 need(fingerprint(publicKey(r.public_key_base64))===b.spki_sha256);
 return b;
}
// input is produced exclusively by a trusted owner read (future locked TX). Never pass HTTP JSON here.
// The contract checks row content; it does NOT attest that the rows were committed, locked, or enrolled legitimately.
export function verifyAppointmentKeyBindings(body,input,config,now){
 try{
  appointmentBytes(body); const b=exact(body,fields('version deployment key_sha256 event_id event_kind role_code subject_binding_id subject_civilization_id subject_persona_user_id actor_binding_id actor_civilization_id actor_persona_user_id actor_civilization_session_id actor_persona_session_id authorizing_event_id revokes_event_id approval_ref subject_operation_key_sha256 issued_at expires_at'));
  const c=exact(config,['deployment','managementPublicKey']);
  need(epoch(now)&&b.issued_at<=now&&now<b.expires_at&&c.deployment===b.deployment&&fingerprint(c.managementPublicKey)===b.key_sha256);
  const x=exact(input,['management','subject']);
  const m=verifyRow(x.management,{deployment:c.deployment,purpose:'appointment_management',role_code:'appointment_admin',binding_id:b.actor_binding_id,civilization_id:b.actor_civilization_id,persona_user_id:b.actor_persona_user_id,spki_sha256:b.key_sha256},now);
  const s=verifyRow(x.subject,{deployment:c.deployment,purpose:'execution_operation',role_code:b.role_code,binding_id:b.subject_binding_id,civilization_id:b.subject_civilization_id,persona_user_id:b.subject_persona_user_id,spki_sha256:b.subject_operation_key_sha256},now);
  need(m.key_binding_id!==s.key_binding_id&&m.signing_key_id!==s.signing_key_id&&m.spki_sha256!==s.spki_sha256&&m.enrollment_evidence_sha256!==s.enrollment_evidence_sha256);
  // Only the exact existing service result shape; revoke target itself must separately pass the R31/V4 DB contract.
  return Object.freeze({management_key_sha256:m.spki_sha256,subject_operation_key_sha256:s.spki_sha256,subject_binding_id:s.binding_id,role_code:s.role_code,event_kind:b.event_kind,revokes_event_id:b.revokes_event_id});
 }catch{throw deny()}
}
