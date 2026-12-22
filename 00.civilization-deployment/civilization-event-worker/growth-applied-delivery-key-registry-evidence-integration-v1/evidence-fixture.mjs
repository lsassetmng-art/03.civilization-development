// Synthetic signatures only; generates SQL for the disposable owner-storage database.
import {createHash,generateKeyPairSync,randomUUID,sign} from 'node:crypto';
import {writeFileSync} from 'node:fs';
import {fields,versions,signedBytes,verifyEnrollment,verifyRevocation} from './growth-applied-delivery-key-enrollment-v1/enrollment.mjs';
const sha=b=>createHash('sha256').update(b).digest('hex'), pair=()=>generateKeyPairSync('ed25519'), der=k=>k.publicKey.export({format:'der',type:'spki'}), pub=k=>der(k).toString('base64'), uid=randomUUID;
const q=s=>"'"+String(s).replaceAll("'","''")+"'", bytes=s=>`decode(${q(s)},'hex')`, pick=(b,ks)=>Object.fromEntries(ks.map(k=>[k,b[k]]));
const env=(kind,b,k)=>({body:b,signature:sign(null,signedBytes(kind,b),k.privateKey).toString('base64url')});
const owner='persona_r37c_key_storage_owner_v1', prefix='persona_r37c_keys.';
const eq=(x,y,label)=>`DO $test$ BEGIN IF (${x}) IS DISTINCT FROM (${y}) THEN RAISE EXCEPTION '${label}'; END IF; END $test$;`;
const denied=(stmt,code,label,match)=>`DO $test$ BEGIN BEGIN ${stmt}; RAISE EXCEPTION 'UNEXPECTED_SUCCESS'; EXCEPTION WHEN OTHERS THEN IF SQLSTATE<>${q(code)}${match?` OR left(SQLERRM,${match.length})<>${q(match)}`:''} THEN RAISE EXCEPTION '${label}:%',SQLSTATE; END IF; END; END $test$;`;
const tx=`BEGIN; SET LOCAL ROLE ${owner}; SET LOCAL statement_timeout='35s';`;
const read=(kind,id)=>`${prefix}read_storage_evidence_v1(${q(kind)},${q(id)}::uuid)`, fresh=(kind,id)=>`${prefix}require_storage_fresh_v1(${q(kind)},${q(id)}::uuid)`;
const json=v=>`${q(JSON.stringify(v))}::jsonb`;
const root=pair(), config={deployment:'isolated-evidence-fixture',root_version:1,root_fingerprint:sha(der(root)),public_key_base64:pub(root),active:true};
function enrollment(role,now,expires=now+119){
 const k=pair(),b={version:versions.enrollment,deployment:config.deployment,key_binding_id:uid(),signing_key_id:'r37c-v4:'+uid(),spki_sha256:sha(der(k)),purpose:role==='appointment_admin'?'appointment_management':'execution_operation',role_code:role,binding_id:uid(),civilization_id:'isolated-evidence-'+uid(),persona_user_id:uid(),valid_from_epoch:now-5,valid_until_epoch:now+3600,enrollment_id:uid(),management_operation_id:uid(),root_version:1,root_fingerprint:config.root_fingerprint,issued_at:now-1,expires_at:expires};
 const e=env('enrollment',b,root),p=env('possession',{version:versions.possession,...pick(b,fields.possession.slice(1,-2)),enrollment_id:b.enrollment_id,enrollment_signed_sha256:sha(Buffer.concat([signedBytes('enrollment',b),Buffer.from(e.signature,'base64url')]))},k);
 const v=verifyEnrollment(e,p,pub(k),pick(b,fields.enrollment.slice(1,-4)),config,now);
 const sql=`${prefix}store_verified_enrollment(${bytes(v.enrollment.canonical_bytes_hex)},${bytes(v.enrollment.signature_hex)},${bytes(v.possession.canonical_bytes_hex)},${bytes(v.possession.signature_hex)},${q(pub(k))})`;
 return {b,v,sql};
}
function revocation(e,now){const b={version:versions.revocation,...pick(e.b,fields.possession.slice(1,-2)),enrollment_evidence_sha256:e.v.enrollment_evidence_sha256,revocation_id:uid(),management_operation_id:uid(),reason:'isolated-evidence-revocation',root_version:1,root_fingerprint:config.root_fingerprint,issued_at:now-1,expires_at:now+119};const v=verifyRevocation(env('revocation',b,root),pick(b,fields.revocation.slice(1,-4)),config,now);return {b,v,sql:`${prefix}store_verified_revocation(${bytes(v.canonical_bytes_hex)},${bytes(v.signature_hex)})`};}
function evidence(e,r){const b=e.b,a=r?.b??b,kind=r?'revoke':'enroll';return {kind,key_binding_id:b.key_binding_id,signing_key_id:b.signing_key_id,authorization_id:r?a.revocation_id:b.enrollment_id,management_operation_id:a.management_operation_id,root_version:a.root_version,root_fingerprint:a.root_fingerprint,signed_sha256:r?r.v.signed_sha256:e.v.enrollment.signed_sha256,proof_sha256:r?null:e.v.possession.signed_sha256,enrollment_evidence_sha256:e.v.enrollment_evidence_sha256,spki_sha256:b.spki_sha256,purpose:b.purpose,role_code:b.role_code,binding_id:b.binding_id,civilization_id:b.civilization_id,persona_user_id:b.persona_user_id,registry_enabled:!r,registry_active:!r,registry_revoked:!!r,binding_revoked:!!r,registry_revocation_exists:!!r,...(r?{}:pick(b,['valid_from_epoch','valid_until_epoch']))};}
const [mode,out,restartOut]=process.argv.slice(2);if(!['--all','--expiry'].includes(mode)||!out||(mode==='--all'&&!restartOut))throw Error('USAGE');
const now=Math.floor(Date.now()/1000),sql=['\\set ON_ERROR_STOP on',eq("current_database()='r37c_registry_fixture' AND current_user='postgres' AND inet_server_addr() IS NULL",'true','R37C_FIXTURE_DB_REQUIRED')], restart=[...sql];
if(mode==='--all'){
 for(const role of ['appointment_admin','applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor']){
  const e=enrollment(role,now),r=revocation(e,now),en=evidence(e),rv=evidence(e,r),eid=e.b.enrollment_id,rid=r.b.revocation_id,bid=e.b.key_binding_id;
  sql.push(tx,eq(e.sql,`${q(bid)}::uuid`,'R37C_EVIDENCE_STORE_ENROLL'),eq(read('enroll',eid),json(en),'R37C_EVIDENCE_ENROLL_EXACT'),eq(fresh('enroll',eid),json(en),'R37C_EVIDENCE_ENROLL_FRESH'),denied(`PERFORM ${read('revoke',eid)}`,'P0001','R37C_EVIDENCE_WRONG_KIND','R37C_EVIDENCE_KIND'),'SET CONSTRAINTS ALL IMMEDIATE; COMMIT;',tx,eq(r.sql,`${q(bid)}::uuid`,'R37C_EVIDENCE_STORE_REVOKE'),eq(read('revoke',rid),json(rv),'R37C_EVIDENCE_REVOKE_EXACT'),eq(fresh('revoke',rid),json(rv),'R37C_EVIDENCE_REVOKE_FRESH'),denied(`PERFORM ${read('enroll',eid)}`,'P0001','R37C_EVIDENCE_REVOKED_ENROLL','R37C_EVIDENCE_ACTIVE_STATE'),'SET CONSTRAINTS ALL IMMEDIATE; COMMIT;');
  restart.push(tx,eq(read('revoke',rid),json(rv),'R37C_EVIDENCE_RESTART_READBACK'),'ROLLBACK;');
 }
 sql.push(tx,denied(`PERFORM ${read('enroll',uid())}`,'P0002','R37C_EVIDENCE_UNKNOWN_ID'),'ROLLBACK;');
 for(const role of ['anon','authenticated','service_role']) sql.push(`BEGIN; SET LOCAL ROLE ${role};`,denied(`PERFORM ${read('enroll',uid())}`,'42501','R37C_EVIDENCE_ROLE_DENIED'),'ROLLBACK;');
 sql.push("SELECT 'R37C_EVIDENCE_ALL_ROLES=PASS';","SELECT 'R37C_EVIDENCE_NEGATIVE_READS=PASS';");restart.push("SELECT 'R37C_EVIDENCE_RESTART_READBACK=PASS';");
 writeFileSync(restartOut,restart.join('\n')+'\n',{flag:'wx',mode:0o600});
}else{
 const e=enrollment('appointment_admin',now,now+15),id=e.b.enrollment_id;sql.push(tx,eq(e.sql,`${q(e.b.key_binding_id)}::uuid`,'R37C_EVIDENCE_EXPIRY_STORE'),eq(read('enroll',id),json(evidence(e)),'R37C_EVIDENCE_EXPIRY_READ'),`SELECT pg_sleep(greatest(0,${e.b.expires_at}+1-extract(epoch FROM clock_timestamp()))::double precision);`,denied(`PERFORM ${fresh('enroll',id)}`,'P0001','R37C_EVIDENCE_EXPIRED_FRESH','R37C_KEY_AUTHORIZATION_EXPIRED'),'ROLLBACK;',eq(`NOT EXISTS(SELECT 1 FROM persona_r37c_keys.authorization_consumption WHERE authorization_id=${q(id)}::uuid) AND NOT EXISTS(SELECT 1 FROM personaos.signing_key_registry WHERE signing_key_id=${q(e.b.signing_key_id)}) AND NOT EXISTS(SELECT 1 FROM persona_r37c_keys.key_binding WHERE key_binding_id=${q(e.b.key_binding_id)}::uuid)`,'true','R37C_EVIDENCE_EXPIRY_ROLLBACK'),"SELECT 'R37C_EVIDENCE_EXPIRY_ROLLBACK=PASS';");
}
writeFileSync(out,sql.join('\n')+'\n',{flag:'wx',mode:0o600});
