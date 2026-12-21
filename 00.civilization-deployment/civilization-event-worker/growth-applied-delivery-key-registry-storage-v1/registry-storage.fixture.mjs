// Emits a synthetic, independently signed PG17 storage test. No DB access or private key output.
import {createHash,generateKeyPairSync,randomUUID,sign} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {resolve} from 'node:path';
import {writeFileSync} from 'node:fs';
import {fields,versions,signedBytes,verifyEnrollment,verifyRevocation} from '../growth-applied-delivery-key-enrollment-v1/enrollment.mjs';
const sha=b=>createHash('sha256').update(b).digest('hex');
const pair=()=>generateKeyPairSync('ed25519');
const der=k=>k.publicKey.export({format:'der',type:'spki'});
const publicB64=k=>der(k).toString('base64');
const uuid=randomUUID;
const pick=(b,ks)=>Object.fromEntries(ks.map(k=>[k,b[k]]));
const env=(kind,b,k)=>({body:b,signature:sign(null,signedBytes(kind,b),k.privateKey).toString('base64url')});
const q=s=>"'"+String(s).replaceAll("'","''")+"'";
const bytes=s=>`decode(${q(s)},'hex')`;
const owner='persona_r37c_key_storage_owner_v1';
const expect=(condition,label)=>`DO $test$ BEGIN IF (${condition}) IS DISTINCT FROM true THEN RAISE EXCEPTION '${label}'; END IF; END $test$;`;
const denied=(stmt,prefix,label)=>`DO $test$ BEGIN BEGIN ${stmt}; RAISE EXCEPTION 'UNEXPECTED_SUCCESS'; EXCEPTION WHEN OTHERS THEN IF left(SQLERRM,${prefix.length})<>${q(prefix)} THEN RAISE EXCEPTION '${label}:%',SQLSTATE; END IF; END; END $test$;`;
const call=(e,pub)=>`persona_r37c_keys.store_verified_enrollment(${bytes(e.enrollment.canonical_bytes_hex)},${bytes(e.enrollment.signature_hex)},${bytes(e.possession.canonical_bytes_hex)},${bytes(e.possession.signature_hex)},${q(pub)})`;
export function buildFixture(now=Math.floor(Date.now()/1000)){
 const root=pair(),legacyA=pair(),legacyB=pair(),subject=pair(),rollback=pair();
 const config={deployment:'isolated-registry-fixture',root_version:1,root_fingerprint:sha(der(root)),public_key_base64:publicB64(root),active:true};
 function enrollment(k,role='applied_delivery_consumer'){
  const b={version:versions.enrollment,deployment:config.deployment,key_binding_id:uuid(),signing_key_id:'r37c-v4:'+uuid(),spki_sha256:sha(der(k)),purpose:'execution_operation',role_code:role,binding_id:uuid(),civilization_id:'isolated-fixture-'+uuid(),persona_user_id:uuid(),valid_from_epoch:now-5,valid_until_epoch:now+3600,enrollment_id:uuid(),management_operation_id:uuid(),root_version:1,root_fingerprint:config.root_fingerprint,issued_at:now-1,expires_at:now+119};
  const e=env('enrollment',b,root), proof=env('possession',{version:versions.possession,...pick(b,fields.possession.slice(1,-2)),enrollment_id:b.enrollment_id,enrollment_signed_sha256:sha(Buffer.concat([signedBytes('enrollment',b),Buffer.from(e.signature,'base64url')]))},k);
  return verifyEnrollment(e,proof,publicB64(k),pick(b,fields.enrollment.slice(1,-4)),config,now);
 }
 const first=enrollment(subject), abort=enrollment(rollback,'applied_delivery_recovery_authorizer'), duplicate=enrollment(subject,'applied_delivery_recovery_executor');
 const rvbody={version:versions.revocation,...pick(first.binding,fields.possession.slice(1,-2)),enrollment_evidence_sha256:first.enrollment_evidence_sha256,revocation_id:uuid(),management_operation_id:uuid(),reason:'private-fixture-reason',root_version:1,root_fingerprint:config.root_fingerprint,issued_at:now-1,expires_at:now+119};
 const rv=verifyRevocation(env('revocation',rvbody,root),pick(rvbody,fields.revocation.slice(1,-4)),config,now);
 const k=q(first.binding.signing_key_id), b=q(first.binding.key_binding_id), ab=q(abort.binding.signing_key_id), rid=q(rvbody.revocation_id), e_id=q(first.enrollment.body.enrollment_id);
 const enroll=call(first,publicB64(subject)), revoke=`persona_r37c_keys.store_verified_revocation(${bytes(rv.canonical_bytes_hex)},${bytes(rv.signature_hex)})`;
 const sql=[`\\set ON_ERROR_STOP on`,expect(`current_database()='r37c_registry_fixture' AND current_user='postgres' AND current_setting('personaos.r37c_registry_fixture_approved',true)='yes'`,'R37C_DISPOSABLE_FIXTURE_REQUIRED'),
 // Legacy seed: both supported key formats, then test the existing non-V4 path.
 `SELECT personaos.register_signing_key('legacy-a','ed25519',${q(der(legacyA).subarray(-32).toString('base64'))},true);`,
 `SELECT personaos.register_signing_key('legacy-b','ed25519',${q(publicB64(legacyB))},false);`,
 `INSERT INTO personaos.pack_manifests VALUES('legacy-pack','fixture',1,'VERIFIED','legacy-a');`,
 `SELECT personaos.require_manifest_usable('legacy-pack','fixture',1);`,
 `BEGIN; SET LOCAL ROLE ${owner};`,expect(`${enroll}=${b}::uuid`,'R37C_ENROLL_RESULT'),`SET CONSTRAINTS ALL IMMEDIATE; COMMIT;`,
 expect(`EXISTS(SELECT 1 FROM persona_r37c_keys.key_binding x JOIN personaos.signing_key_registry y USING(signing_key_id) JOIN persona_r37c_keys.authorization_consumption a ON a.authorization_id=x.enrollment_id WHERE x.key_binding_id=${b}::uuid AND x.enrollment_evidence_sha256=${q(first.enrollment_evidence_sha256)} AND a.signed_sha256=${q(first.enrollment.signed_sha256)} AND a.proof_sha256=${q(first.possession.signed_sha256)} AND y.is_enabled AND y.is_active AND NOT y.is_revoked)`,'R37C_ENROLL_EXACT'),
 `BEGIN; SET LOCAL ROLE ${owner};`,denied(`PERFORM ${enroll}`,'R37C_KEY_AUTHORIZATION_REUSED','R37C_REPLAY'),`COMMIT;`,
 `BEGIN; SET LOCAL ROLE ${owner};`,denied(`PERFORM ${call(duplicate,publicB64(subject))}`,'duplicate key value violates unique constraint','R37C_DUPLICATE_FP'),`COMMIT;`,
 `BEGIN; SET LOCAL ROLE ${owner};`,expect(`${call(abort,publicB64(rollback))}=${q(abort.binding.key_binding_id)}::uuid`,'R37C_ABORT_ENROLL'),`ROLLBACK;`,
 expect(`NOT EXISTS(SELECT 1 FROM personaos.signing_key_registry WHERE signing_key_id=${ab}) AND NOT EXISTS(SELECT 1 FROM persona_r37c_keys.key_binding WHERE signing_key_id=${ab}) AND NOT EXISTS(SELECT 1 FROM persona_r37c_keys.authorization_consumption WHERE authorization_id=${q(abort.enrollment.body.enrollment_id)}::uuid)`,'R37C_ATOMIC_ROLLBACK'),
 `SELECT personaos.register_signing_key('legacy-b','ed25519',${q(publicB64(legacyB))},true);`,
 expect(`(SELECT is_active FROM personaos.signing_key_registry WHERE signing_key_id=${k}) AND (SELECT is_active FROM personaos.signing_key_registry WHERE signing_key_id='legacy-b') AND NOT (SELECT is_active FROM personaos.signing_key_registry WHERE signing_key_id='legacy-a')`,'R37C_LEGACY_ACTIVATION_ISOLATED'),
 `BEGIN; SET LOCAL ROLE service_role;`,denied(`PERFORM personaos.register_signing_key(${k},'ed25519',${q(publicB64(legacyA))},true)`,'R37C_V4_LEGACY_REGISTRATION_DENIED','R37C_RESERVED_LEGACY'),denied(`UPDATE personaos.signing_key_registry SET is_active=false WHERE signing_key_id=${k}`,'R37C_V4_REGISTRY_WRITE_DENIED','R37C_DIRECT_UPDATE'),denied(`DELETE FROM personaos.signing_key_registry WHERE signing_key_id=${k}`,'R37C_V4_REGISTRY_WRITE_DENIED','R37C_DIRECT_DELETE'),denied(`PERFORM personaos.register_signing_key('legacy-collision','ed25519',${q(der(subject).subarray(-32).toString('base64'))},false)`,'R37C_LEGACY_KEY_COLLISION_OR_UNKNOWN','R37C_LEGACY_DUPLICATE'),`COMMIT;`,
 `BEGIN; SET LOCAL ROLE ${owner};`,expect(`${revoke}=${b}::uuid`,'R37C_REVOKE_RESULT'),`SET CONSTRAINTS ALL IMMEDIATE; COMMIT;`,
 expect(`EXISTS(SELECT 1 FROM personaos.signing_key_registry y JOIN persona_r37c_keys.key_binding x USING(signing_key_id) JOIN persona_r37c_keys.binding_revocation z USING(key_binding_id) JOIN personaos.revocation_list r ON r.revocation_id=z.registry_revocation_id JOIN persona_r37c_keys.authorization_consumption a ON a.authorization_id=z.revocation_id WHERE x.key_binding_id=${b}::uuid AND y.is_revoked AND NOT y.is_active AND NOT y.is_enabled AND r.reason='R37C_V4_KEY_REVOKED' AND r.kind='SIGNING_KEY' AND a.signed_sha256=${q(rv.signed_sha256)} AND r.revoked_at=y.revoked_at)`,'R37C_REVOCATION_EXACT'),
 `BEGIN; SET LOCAL ROLE ${owner};`,denied(`PERFORM ${revoke}`,'R37C_KEY_REVOCATION_CONTEXT','R37C_REVOKE_REPLAY'),denied(`UPDATE persona_r37c_keys.authorization_consumption SET root_version=2 WHERE authorization_id=${e_id}::uuid`,'R37C_KEY_EVIDENCE_IMMUTABLE','R37C_EVIDENCE_MUTATION'),`COMMIT;`,
 `BEGIN; SET LOCAL ROLE service_role;`,denied(`DELETE FROM personaos.revocation_list WHERE revocation_id=${rid}::uuid`,'R37C_V4_REVOCATION_WRITE_DENIED','R37C_REVOCATION_DELETE'),`COMMIT;`,
 `SELECT personaos.require_manifest_usable('legacy-pack','fixture',1);`,expect(`md5((SELECT prosrc FROM pg_proc WHERE oid='personaos.require_manifest_usable(text,text,integer)'::regprocedure))='542d7d424f3f89b3477fc77f5383d807'`,'R37C_LEGACY_MANIFEST_BODY'),
 `SELECT 'R37C_REGISTRY_OWNER_FIXTURE=PASS';`];
 return {sql:sql.join('\n')+'\n', evidence:{enrollment:first,revocation:rv}};
}
if(process.argv[1]&&resolve(process.argv[1])===fileURLToPath(import.meta.url)){
 if(process.argv.length!==4||process.argv[2]!=='--emit-fixture')throw Error('USAGE: --emit-fixture <new-sql-file>');
 writeFileSync(process.argv[3],buildFixture().sql,{flag:'wx',mode:0o600});
 console.log('R37C_SIGNED_FIXTURE_EMITTED=PASS');
}
