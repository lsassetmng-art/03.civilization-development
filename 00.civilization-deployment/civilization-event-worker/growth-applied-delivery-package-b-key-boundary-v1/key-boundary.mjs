// Persona-owned read verification; does not issue, admit, execute, or consume an operation.
import {createPublicKey} from 'node:crypto';
import {types} from 'node:util';
import {fingerprint} from '../growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {appointmentBytes,newRoles} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
const denied=()=>Error('R37C_B_KEY_BOUNDARY_DENIED');
const need=v=>{if(!v)throw denied()};
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const uuid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const epoch=x=>Number.isSafeInteger(x)&&x>0;
const cid=x=>typeof x==='string'&&Buffer.byteLength(x)>0&&Buffer.byteLength(x)<=256&&x===x.trim()&&!/[\u0000-\u001f\u007f\ud800-\udfff]/u.test(x);
const dep=x=>typeof x==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(x);
function exact(x,ks){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})))}
const words=x=>x.split(' ');
const rk=words('signing_key_id alg public_key_base64 is_enabled is_active is_revoked revoked_at');
const bk=words('key_binding_id signing_key_id spki_sha256 deployment purpose role_code binding_id civilization_id persona_user_id enrollment_evidence_sha256 valid_from_epoch valid_until_epoch');
const ok=words('registry binding binding_revocation_exists registry_revocation_exists');
const originalKeys=words('event_id event_kind deployment role_code subject_binding_id subject_civilization_id subject_persona_user_id subject_operation_key_sha256');
const pk=s=>{need(typeof s==='string'&&/^[A-Za-z0-9+/]{59}=$/.test(s));const d=Buffer.from(s,'base64');need(d.length===44&&d.toString('base64')===s);const k=createPublicKey({key:d,format:'der',type:'spki'});need(k.asymmetricKeyType==='ed25519'&&k.export({format:'der',type:'spki'}).equals(d));return k};
function row(input,expected,now,historical=false){
 const x=exact(input,ok),r=exact(x.registry,rk),b=exact(x.binding,bk);
 need(epoch(now)&&dep(expected.deployment)&&uuid(expected.binding_id)&&cid(expected.civilization_id)&&uuid(expected.persona_user_id)&&hex(expected.spki_sha256));
 need(uuid(b.key_binding_id)&&typeof r.signing_key_id==='string'&&r.signing_key_id.startsWith('r37c-v4:')&&uuid(r.signing_key_id.slice(8))&&b.signing_key_id===r.signing_key_id&&r.alg==='ed25519'&&hex(b.enrollment_evidence_sha256));
 need(epoch(b.valid_from_epoch)&&epoch(b.valid_until_epoch)&&b.valid_until_epoch>b.valid_from_epoch&&b.valid_from_epoch<=now);
 for(const [k,v] of Object.entries(expected))need(b[k]===v);
 const key=pk(r.public_key_base64);need(fingerprint(key)===b.spki_sha256);
 const active=r.is_enabled===true&&r.is_active===true&&r.is_revoked===false&&r.revoked_at===null&&x.binding_revocation_exists===false&&x.registry_revocation_exists===false;
 const revoked=r.is_enabled===false&&r.is_active===false&&r.is_revoked===true&&typeof r.revoked_at==='string'&&Number.isFinite(Date.parse(r.revoked_at))&&Date.parse(r.revoked_at)<(now+1)*1000&&x.binding_revocation_exists===true&&x.registry_revocation_exists===true;
 need(historical?(active||revoked):(active&&now<b.valid_until_epoch));
 return {b,key};
}
export function verifyAppointmentKeyBoundary(body,ownerRead,config,now){
 try{appointmentBytes(body);const c=exact(config,['deployment','managementPublicKey']);need(c.deployment===body.deployment&&fingerprint(c.managementPublicKey)===body.key_sha256&&body.issued_at<=now&&now<body.expires_at);
  const x=exact(ownerRead,['management','subject','original_appointment']);
  const m=row(x.management,{deployment:c.deployment,purpose:'appointment_management',role_code:'appointment_admin',binding_id:body.actor_binding_id,civilization_id:body.actor_civilization_id,persona_user_id:body.actor_persona_user_id,spki_sha256:body.key_sha256},now).b;
  const revoke=body.event_kind==='revoke';
  const s=row(x.subject,{deployment:c.deployment,purpose:'execution_operation',role_code:body.role_code,binding_id:body.subject_binding_id,civilization_id:body.subject_civilization_id,persona_user_id:body.subject_persona_user_id,spki_sha256:body.subject_operation_key_sha256},now,revoke).b;
  need(m.key_binding_id!==s.key_binding_id&&m.signing_key_id!==s.signing_key_id&&m.spki_sha256!==s.spki_sha256&&m.enrollment_evidence_sha256!==s.enrollment_evidence_sha256);
  if(revoke){const o=exact(x.original_appointment,originalKeys);need(o.event_kind==='appoint'&&o.event_id===body.revokes_event_id&&['deployment','role_code','subject_binding_id','subject_civilization_id','subject_persona_user_id','subject_operation_key_sha256'].every(k=>o[k]===body[k]));}else need(x.original_appointment===null);
  return Object.freeze({management_key_sha256:m.spki_sha256,subject_operation_key_sha256:s.spki_sha256,subject_binding_id:s.binding_id,role_code:s.role_code,event_kind:body.event_kind,revokes_event_id:body.revokes_event_id});
 }catch{throw denied()}
}
// Only V4 new execution roles. No historical key accepted, no appointment or consumption permission implied.
export function verifyActiveExecutionKey(ownerRead,expected,now){
 try{const e=exact(expected,words('deployment role_code binding_id civilization_id persona_user_id spki_sha256'));need(newRoles.includes(e.role_code));return row(ownerRead,{...e,purpose:'execution_operation'},now).key;}catch{throw denied()}
}
