// Storage rehearsal only: the verified R36 disposable cluster and synthetic fixture identities.
// No runtime role, no real Auth, no consumption or clearance. No signed bytes printed.
import assert from 'node:assert/strict';
import {spawnSync} from 'node:child_process';
import {readFileSync,realpathSync} from 'node:fs';
import {generateKeyPairSync,randomUUID,sign} from 'node:crypto';
import {appointmentBytes,newRoles} from './growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
import {fingerprint} from './growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {prepareAppointmentStorageEvidence} from './growth-applied-delivery-execution-appointment-storage-v4/appointment-storage.mjs';
const [work,port]=process.argv.slice(2);
assert(work && realpathSync(work)===work && realpathSync(work+'/s')===work+'/s' && /^\d{1,5}$/.test(port) && Number(port)>1024 && Number(port)<=65535);
assert.equal(readFileSync(work+'/db/PG_VERSION','utf8').trim(),'17');
const sc='persona_admin',owner='persona_admin_storage_owner_v1';
function sql(q,{role=owner,error=null}={}) {
 assert([owner,'r31_applied_appoint_registrar_v3','r31_applied_appoint_executor_v3',''].includes(role));
 const r=spawnSync('psql',['-X','-qAt','-w','-v','ON_ERROR_STOP=1','-h',work+'/s','-p',port,'-U','d23b_fixture_super','-d','persona_fixture'],{encoding:'utf8',input:`SET timezone='UTC'; SET statement_timeout='12s'; SET lock_timeout='3s'; ${role?'SET ROLE '+role+';':''}\n${q}\n`,maxBuffer:2*1024*1024});
 assert.ifError(r.error);
 if(error){assert.notEqual(r.status,0,'unexpected success');assert(r.stderr.includes(error),'unexpected rejection: '+r.stderr.split('\n')[0].slice(0,200));return;}
 assert.equal(r.status,0,r.stderr.split('\n')[0].slice(0,200));return r.stdout.trim();
}
const j=x=>`convert_from(decode('${Buffer.from(JSON.stringify(x)).toString('hex')}','hex'),'UTF8')::jsonb`;
const q=x=>`convert_from(decode('${Buffer.from(String(x)).toString('hex')}','hex'),'UTF8')`;
const h=x=>{assert(/^[a-f0-9]+$/.test(x)&&x.length%2===0);return `decode('${x}','hex')`};
assert.equal(sql("SELECT current_database()||'|'||current_setting('server_version_num')||'|'||(inet_server_addr() IS NULL)::text"),'persona_fixture|170011|true');
const root='aaaaaaaa-0000-4000-8000-000000000001';
const [a,b]=JSON.parse(sql(`SELECT jsonb_agg(to_jsonb(t) ORDER BY event_id) FROM ${sc}.appointment_event t WHERE event_id IN ('${root}','aaaaaaaa-0000-4000-8000-000000000002')`));
assert.equal(a.event_id,root);assert.equal(a.role_code,'appointment_admin');assert(a.subject_persona_user_id!==b.subject_persona_user_id);
// The unchanged R36 fixture HTTPS verifier issued these claims during its existing test session. No production token.
const claims=JSON.parse(readFileSync(work+'/r37c-grantor-claims.json','utf8'));
assert.equal(claims.aal,'aal2');assert.equal(claims.sub,a.subject_persona_user_id);assert.equal(claims.session_id,a.actor_persona_session_id);
assert.equal(sql(`SELECT integration.private_verify_persona_session_v1(${j(claims)})`),a.subject_persona_user_id,'fixture grantor session preflight');
assert.equal(sql(`SELECT ${sc}.find_unrevoked_appointment_v1(${q(a.subject_binding_id)}::uuid,${q(a.subject_civilization_id)},${q(a.subject_persona_user_id)}::uuid,'appointment_admin')`),root);
const kp=generateKeyPairSync('ed25519'),cfg={deployment:'isolated-r37c-appointment',publicKey:kp.publicKey},ops=newRoles.map(()=>fingerprint(generateKeyPairSync('ed25519').publicKey));
const make=(role,key,revokes=null,patch={})=>{const t=Math.floor(Date.now()/1000);const body={version:'persona-admin-applied-delivery-execution-appointment-v4',deployment:cfg.deployment,key_sha256:fingerprint(kp.publicKey),event_id:randomUUID(),event_kind:revokes?'revoke':'appoint',role_code:role,subject_binding_id:b.subject_binding_id,subject_civilization_id:b.subject_civilization_id,subject_persona_user_id:b.subject_persona_user_id,actor_binding_id:a.subject_binding_id,actor_civilization_id:a.subject_civilization_id,actor_persona_user_id:a.subject_persona_user_id,actor_civilization_session_id:a.actor_civilization_session_id,actor_persona_session_id:a.actor_persona_session_id,authorizing_event_id:root,revokes_event_id:revokes,approval_ref:randomUUID(),subject_operation_key_sha256:key,issued_at:t-1,expires_at:t+240,...patch};return prepareAppointmentStorageEvidence({body,signature:sign(null,appointmentBytes(body),kp.privateKey).toString('base64url')},cfg,t);};
const args=(v,c=claims)=>[j(v.event),j(v.envelope),h(v.canonical_bytes_hex),h(v.signature_hex),j(c)].join(',');
const prep=(v,c=claims)=>`SELECT ${sc}.prepare_execution_appointment_v4(${args(v,c)});`;
const record=(v,c=claims)=>`SELECT ${sc}.record_execution_appointment_v4(${args(v,c)});`;
const lookup=(role,key)=>sql(`SELECT ${sc}.find_execution_appointment_v4(${q(b.subject_binding_id)}::uuid,${q(b.subject_civilization_id)},${q(b.subject_persona_user_id)}::uuid,${q(role)},${q(key)})`);
const snapshot=()=>sql(`SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(t) ORDER BY event_id) FROM ${sc}.appointment_event t),(SELECT jsonb_agg(to_jsonb(t) ORDER BY approval_ref) FROM ${sc}.appointment_operation_approval t),(SELECT jsonb_agg(to_jsonb(t) ORDER BY event_id) FROM ${sc}.execution_appointment_evidence_v4 t))::text,'UTF8')),'hex')`);
const exact=v=>{const x=JSON.parse(sql(`SELECT jsonb_build_object('event',to_jsonb(e)-'recorded_at','envelope',a.signed_envelope,'bytes',encode(s.canonical_bytes,'hex'),'signature',encode(s.signature_bytes,'hex'),'key',s.subject_operation_key_sha256,'digest',s.signed_sha256,'approved',a.approved_event) FROM ${sc}.appointment_event e JOIN ${sc}.appointment_operation_approval a USING(approval_ref) JOIN ${sc}.execution_appointment_evidence_v4 s ON s.event_id=e.event_id WHERE e.event_id=${q(v.event.event_id)}::uuid`));assert.deepEqual(x,{event:v.event,envelope:v.envelope,bytes:v.canonical_bytes_hex,signature:v.signature_hex,key:v.subject_operation_key_sha256,digest:v.event.evidence_sha256,approved:v.event});};
let n=0;function test(name,fn){fn();n++;console.log('PASS|R37C_V4_'+name)}
const v0=make(newRoles[0],ops[0]);
test('MFA_AND_GRANTOR_DENIED',()=>{const before=snapshot();sql(prep(v0,{...claims,aal:'aal1'}),{error:'R37C_V4_SESSION_DENIED'});const wrong=make(newRoles[0],ops[0],null,{authorizing_event_id:randomUUID()});sql(prep(wrong),{error:'R37C_V4_GRANTOR_DENIED'});assert.equal(snapshot(),before);});
test('RECORD_WITHOUT_PREPARE_DENIED',()=>{const before=snapshot();sql(record(v0),{error:'R37C_V4_APPROVAL_NOT_EXECUTABLE'});assert.equal(snapshot(),before);});
test('TRANSACTION_ROLLBACK',()=>{const before=snapshot();sql('BEGIN;'+prep(v0)+record(v0)+'ROLLBACK;');assert.equal(snapshot(),before);assert.equal(lookup(newRoles[0],ops[0]),'');});
const grants=[];
for(let i=0;i<newRoles.length;i++)test('APPOINT_'+newRoles[i],()=>{const v=make(newRoles[i],ops[i]);assert.equal(sql(prep(v)),v.event.approval_ref);assert.equal(sql(record(v)),v.event.event_id);assert.equal(lookup(newRoles[i],ops[i]),v.event.event_id);assert.equal(lookup(newRoles[i],'f'.repeat(64)),'');exact(v);grants.push(v);});
test('SINGLE_CONSUMPTION_AND_DUPLICATE_ACTIVE',()=>{const before=snapshot();sql(record(grants[0]),{error:'R37C_V4_APPROVAL_NOT_EXECUTABLE'});const dupe=make(newRoles[0],ops[0]);sql('BEGIN;'+prep(dupe)+record(dupe)+'COMMIT;',{error:'R37C_V4_ACTIVE_EXISTS'});assert.equal(snapshot(),before);});
test('WRONG_REVOKE_KEY_DENIED',()=>{const before=snapshot(),v=make(newRoles[0],ops[1],grants[0].event.event_id);sql('BEGIN;'+prep(v)+record(v)+'COMMIT;',{error:'R37C_V4_REVOKE_KEY_DENIED'});assert.equal(snapshot(),before);});
for(let i=0;i<newRoles.length;i++)test('REVOKE_'+newRoles[i],()=>{const v=make(newRoles[i],ops[i],grants[i].event.event_id);assert.equal(sql(prep(v)),v.event.approval_ref);assert.equal(sql(record(v)),v.event.event_id);assert.equal(lookup(newRoles[i],ops[i]),'');for(let k=i+1;k<newRoles.length;k++)assert.equal(lookup(newRoles[k],ops[k]),grants[k].event.event_id);exact(v);exact(grants[i]);});
test('PRIVATE_ACL_AND_IMMUTABLE',()=>{const before=snapshot();for(const role of ['r31_applied_appoint_registrar_v3','r31_applied_appoint_executor_v3']){assert.equal(sql(`SELECT has_function_privilege(current_user,'${sc}.prepare_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)','EXECUTE')`,{role}),'f');sql(`SELECT * FROM ${sc}.execution_appointment_evidence_v4`,{role,error:'permission denied'});}sql(`TRUNCATE ${sc}.execution_appointment_evidence_v4`,{error:'D2_IMMUTABLE_HISTORY'});assert.equal(snapshot(),before);});
assert.equal(n,12);assert.equal(sql(`SELECT count(*) FROM ${sc}.execution_appointment_evidence_v4`),'6');console.log('R37C_V4_OWNER_FIXTURE_PASS='+n);
