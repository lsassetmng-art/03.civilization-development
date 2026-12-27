'use strict';
const fs=require('node:fs'),p=require('node:path'),a=require('node:assert/strict'),crypto=require('node:crypto');const [src,out]=process.argv.slice(2),sha=x=>crypto.createHash('sha256').update(x).digest('hex');const one=(s,x,y)=>{a.equal(s.split(x).length,2,'fixture anchor '+x.slice(0,100));return s.replace(x,()=>y)};
let js=fs.readFileSync(p.join(src,'live-fixture-fault-both.mjs'),'utf8');a.equal(sha(js),'d6221039798398694fc43c10018a866c2fab63770b5e9da51566cdf60e5cdc58');
js=one(js,"import {createDestinationCommitCutClient} from './commit-cut-both.mjs';","import {createDestinationCommitCutClient} from '../growth-applied-delivery-package-d-business-fault-both-v1/commit-cut-both.mjs';\nimport {createClaimBoundSigner,createClaimBoundSigningPort} from './claim-bound-signer.mjs';\nimport {createSignerAdmissionPg} from './admission-pg.mjs';");
const old=" async function issue(cmd,k,authorize,run=runIssue){return createDurablePermitIssuer({config:k.cfg,runTransaction:run,authorize,signPermitBytes:bytes=>sign(null,bytes,k.permit.privateKey).toString('base64url')}).issue(cmd)}";
const next=` // Dedicated admission TLS identities. Fixture process still owns both ephemeral keys; not OS-user isolation.
 const signerSides=['persona','civilization'],signerPorts={},signerAdapters={},signerTested=new Set(),signedAdmissionIds=new Set();
 for(const side of signerSides){const password=readFileSync(work+'/d-signer-'+side+'-password','utf8').trim();assert.match(password,/^[0-9a-f]{48}$/);signerPorts[side]=createSignerAdmissionPg({destination:side,config:{...configs.issuer,user:'r37d_c_test_sign_'+side,password},Client:DiagnosticClient});}
 for(const side of signerSides){const k=keysets[side],trustedConfig={deployment:k.cfg.deployment,destination:side,permit_public_key_base64:k.cfg.permit_public_key_base64};const signer=createClaimBoundSigner({trustedConfig,privateKey:k.permit.privateKey,admit:signerPorts[side]});signerAdapters[side]=createClaimBoundSigningPort({trustedConfig,requestSignature:async q=>{const first=!signerTested.has(side);if(first){const wrong=side==='persona'?'civilization':'persona';assert.notEqual((await signerPorts[wrong](q)).status,'COMMITTED');assert.notEqual((await signerPorts[side]({...q,canonical_sha256:'f'.repeat(64)})).status,'COMMITTED');}const sig=await signer.issue(q);assert(!signedAdmissionIds.has(q.operation_id));signedAdmissionIds.add(q.operation_id);if(first){await assert.rejects(signer.issue(q));signerTested.add(side);}return sig;}});}
 async function issue(cmd,k,authorize,run=runIssue){return createDurablePermitIssuer({config:k.cfg,runTransaction:run,authorize,signPermitBytes:signerAdapters[k.cfg.destination]}).issue(cmd)}`;
js=one(js,old,next);js=one(js," await absent();console.log('R37C_C_LIVE_STOP_NO_WRITE=PASS');"," await absent();console.log('R37C_C_LIVE_STOP_NO_WRITE=PASS');\n phase='signer_admission_exact';assert.equal(signerTested.size,2);assert.equal(signedAdmissionIds.size,16);const signerRows=(await pc.query('SELECT operation_id::text AS id,destination FROM persona_r37c_delivery.signer_admission_v1 ORDER BY operation_id')).rows;assert.equal(signerRows.length,16);assert.deepEqual(new Set(signerRows.map(x=>x.id)),signedAdmissionIds);assert.equal(signerRows.filter(x=>x.destination==='persona').length,12);assert.equal(signerRows.filter(x=>x.destination==='civilization').length,4);console.log('R37D_SIGNER_CLAIM_BOUND_TLS=PASS');");
let sh=fs.readFileSync(p.join(src,'run-live-fixture-fault-both.sh'),'utf8');a.equal(sha(sh),'75368a85023d9020f7d5d6527398f1d9660052983dda1083b462514716ff3dda');
const stage='growth-applied-delivery-package-d-claim-bound-signer-v1';sh=one(sh,'echo R37C_C_DURABLE_OWNER_ACL=PASS\n',`echo R37C_C_DURABLE_OWNER_ACL=PASS
sg="$stage/r37c/${stage}"
a_install reg "$sg/persona-signer-admission.sql" persona.r37d_signer_install_approved "SELECT to_regclass('persona_r37c_delivery.signer_admission_v1') IS NULL AND to_regrole('r37d_c_sign_persona_v1') IS NULL AND to_regrole('r37d_c_sign_civilization_v1') IS NULL" R37D_SIGNER_INSTALL_DENIED
for side in persona civilization; do
 cap="r37d_c_sign_\${side}_v1"; login="r37d_c_test_sign_$side"
 [[ $(reg -At -c "SELECT NOT has_table_privilege('$cap','persona_r37c_delivery.signer_admission_v1','SELECT,INSERT,UPDATE,DELETE,TRUNCATE') AND NOT has_table_privilege('$cap','persona_r37c_delivery.permit_issue_claim_v1','SELECT,INSERT,UPDATE,DELETE,TRUNCATE') AND NOT has_function_privilege('$cap','persona_r37c_delivery.claim_permit_issue_v1(jsonb,jsonb)','EXECUTE') AND has_function_privilege('$cap','persona_r37c_delivery.signer_admit_v1(uuid,text,uuid)','EXECUTE') AND NOT has_function_privilege('r37c_b_execute_v1','persona_r37c_delivery.signer_admit_v1(uuid,text,uuid)','EXECUTE')") == t ]]
 printf '%s\\n' "hostssl r37c_registry_fixture $login 127.0.0.1/32 scram-sha-256" >> "$work/d-business/persona/db/pg_hba.conf"
 openssl rand -hex 24 > "$work/d-signer-$side-password"; chmod 600 "$work/d-signer-$side-password"; pw=$(cat "$work/d-signer-$side-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]
 printf "CREATE ROLE %s LOGIN NOINHERIT NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION NOBYPASSRLS PASSWORD '%s';\\nGRANT %s TO %s WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\\n" "$login" "$pw" "$cap" "$login" | reg >/dev/null; unset pw
done
d_reload_both
echo R37D_SIGNER_INSTALL_ACL=PASS
`);
sh=one(sh,'growth-applied-delivery-package-d-business-fault-both-v1/live-fixture-fault-both.mjs',`${stage}/live-fixture-signer.mjs`);sh=one(sh,'R37D_BUSINESS_REAL_[A-Z_]+=PASS|','R37D_BUSINESS_REAL_[A-Z_]+=PASS|R37D_SIGNER_[A-Z_]+=PASS|');
sh=one(sh,'echo R37C_C_LIVE_AUTH_LOGINS_REMOVED=PASS\n',`echo R37C_C_LIVE_AUTH_LOGINS_REMOVED=PASS
grep -Fxq R37D_SIGNER_CLAIM_BOUND_TLS=PASS "$work/c-fixture.log"
[[ $(reg -At -c "SELECT (SELECT count(*) FROM persona_r37c_delivery.signer_admission_v1)=16 AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.signer_admission_v1 a JOIN persona_r37c_delivery.permit_issue_claim_v1 c USING(operation_id) WHERE a.canonical_sha256<>c.canonical_sha256 OR a.destination<>c.body->>'destination' OR a.writer_xid=c.writer_xid)") == t ]]
echo R37D_SIGNER_CLAIM_BOUND_TLS=PASS
for side in persona civilization; do reg -c "DROP ROLE r37d_c_test_sign_$side;" >/dev/null; rm -f -- "$work/d-signer-$side-password"; done
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN('r37d_c_test_sign_persona','r37d_c_test_sign_civilization'))") == t ]]
signer_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_agg(to_jsonb(x) ORDER BY operation_id)::text,'UTF8')),'hex') FROM persona_r37c_delivery.signer_admission_v1 x"; }
signer_before=$(signer_digest); [[ $signer_before =~ ^[0-9a-f]{64}$ ]]
`);
sh=one(sh,'echo R37C_C_DURABLE_RESTART_EXACT=PASS\n','echo R37C_C_DURABLE_RESTART_EXACT=PASS\n[[ $(signer_digest) == "$signer_before" ]]\necho R37D_SIGNER_RESTART_EXACT=PASS\n');
fs.mkdirSync(out,{recursive:true});fs.writeFileSync(p.join(out,'live-fixture-signer.mjs'),js);fs.writeFileSync(p.join(out,'run-live-fixture-signer.sh'),sh);
