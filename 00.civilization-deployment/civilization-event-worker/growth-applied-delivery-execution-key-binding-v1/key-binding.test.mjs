import {test} from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,randomUUID} from 'node:crypto';
import {fingerprint} from '../growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {newRoles} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
import {verifyAppointmentKeyBindings} from './key-binding.mjs';
const now=1700000000, keys=Array.from({length:3},()=>generateKeyPairSync('ed25519').publicKey),uuid=randomUUID;
const fp=k=>fingerprint(k),pub=k=>k.export({format:'der',type:'spki'}).toString('base64');
function fixture(role=newRoles[0],kind='appoint'){
 const b={version:'persona-admin-applied-delivery-execution-appointment-v4',deployment:'isolated-test',key_sha256:fp(keys[0]),event_id:uuid(),event_kind:kind,role_code:role,subject_binding_id:uuid(),subject_civilization_id:'subject',subject_persona_user_id:uuid(),actor_binding_id:uuid(),actor_civilization_id:'actor',actor_persona_user_id:uuid(),actor_civilization_session_id:uuid(),actor_persona_session_id:uuid(),authorizing_event_id:uuid(),revokes_event_id:kind==='revoke'?uuid():null,approval_ref:uuid(),subject_operation_key_sha256:fp(keys[1]),issued_at:now-1,expires_at:now+1};
 function row(management){const k=keys[management?0:1],prefix=management?'actor':'subject',keyid=management?'management-fixture':'operation-fixture';return {registry:{signing_key_id:keyid,alg:'ed25519',public_key_base64:pub(k),is_enabled:true,is_active:true,is_revoked:false,revoked_at:null},binding:{key_binding_id:uuid(),signing_key_id:keyid,spki_sha256:fp(k),deployment:b.deployment,purpose:management?'appointment_management':'execution_operation',role_code:management?'appointment_admin':role,binding_id:b[prefix+'_binding_id'],civilization_id:b[prefix+'_civilization_id'],persona_user_id:b[prefix+'_persona_user_id'],enrollment_evidence_sha256:(management?'a':'b').repeat(64),valid_from_epoch:now-100,valid_until_epoch:now+100},binding_revocation_exists:false,registry_revocation_exists:false};}
 return {b,x:{management:row(true),subject:row(false)},c:{deployment:b.deployment,managementPublicKey:keys[0]},now};
}
const run=f=>verifyAppointmentKeyBindings(f.b,f.x,f.c,f.now);
for(const role of newRoles)for(const kind of ['appoint','revoke'])test(role+' '+kind,()=>{const f=fixture(role,kind);assert.deepEqual(run(f),{management_key_sha256:f.b.key_sha256,subject_operation_key_sha256:f.b.subject_operation_key_sha256,subject_binding_id:f.b.subject_binding_id,role_code:role,event_kind:kind,revokes_event_id:f.b.revokes_event_id});assert(Object.isFrozen(run(f)));});
const deny=(name,change)=>test(name,()=>{const f=fixture();change(f);assert.throws(()=>run(f),/^Error: R37C_KEY_BINDING_DENIED$/)});
for(const side of ['management','subject']){
 for(const [field,val] of Object.entries({signing_key_id:'wrong-id',alg:'rsa',public_key_base64:pub(keys[2]),is_enabled:false,is_active:false,is_revoked:true,revoked_at:'2026-12-21'}))deny(side+' registry '+field,f=>f.x[side].registry[field]=val);
 for(const [field,val] of Object.entries({key_binding_id:'bad',signing_key_id:'wrong-id',spki_sha256:fp(keys[2]),deployment:'other',purpose:'world_signing',role_code:'applied_delivery_reviewer',binding_id:uuid(),civilization_id:'wrong',persona_user_id:uuid(),enrollment_evidence_sha256:'bad',valid_from_epoch:now+1,valid_until_epoch:now}))deny(side+' binding '+field,f=>f.x[side].binding[field]=val);
 deny(side+' binding revoked',f=>f.x[side].binding_revocation_exists=true);
 deny(side+' registry revoked',f=>f.x[side].registry_revocation_exists=true);
 deny(side+' unknown revocation status',f=>delete f.x[side].registry_revocation_exists);
 deny(side+' raw key',f=>f.x[side].registry.public_key_base64=keys[0].export({format:'der',type:'spki'}).subarray(-32).toString('base64'));
 deny(side+' noncanonical base64',f=>f.x[side].registry.public_key_base64+='=');
 deny(side+' accessor',f=>Object.defineProperty(f.x[side].binding,'purpose',{enumerable:true,get(){throw Error('must not invoke')}}));
}
deny('wrong configured management key',f=>f.c.managementPublicKey=keys[2]);
deny('wrong configured deployment',f=>f.c.deployment='other');
deny('expired appointment',f=>f.now=f.b.expires_at);
deny('shared key id',f=>{f.x.subject.registry.signing_key_id=f.x.management.registry.signing_key_id;f.x.subject.binding.signing_key_id=f.x.management.binding.signing_key_id});
deny('shared binding id',f=>f.x.subject.binding.key_binding_id=f.x.management.binding.key_binding_id);
deny('shared enrollment evidence',f=>f.x.subject.binding.enrollment_evidence_sha256=f.x.management.binding.enrollment_evidence_sha256);
deny('owner read missing',f=>f.x.subject=null);
deny('extra owner row',f=>f.x.extra={});
deny('proxy row',f=>f.x.subject=new Proxy(f.x.subject,{}));
deny('body role tamper',f=>f.b.role_code='applied_delivery_reviewer');
