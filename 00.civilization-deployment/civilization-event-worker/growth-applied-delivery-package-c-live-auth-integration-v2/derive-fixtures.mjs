import assert from 'node:assert/strict';import {readFileSync,writeFileSync} from 'node:fs';import {createHash} from 'node:crypto';
const sha=x=>createHash('sha256').update(x).digest('hex');const read=(dir,n,h)=>{const x=readFileSync(new URL('../'+dir+'/'+n,import.meta.url),'utf8');assert.equal(sha(x),h);return x};const one=(s,a,b)=>{assert.equal(s.split(a).length,2,a.slice(0,200));return s.replace(a,()=>b)};
const old='growth-applied-delivery-package-c-dedicated-transport-v1',rec='growth-applied-delivery-package-c-recovery-reader-v1',next='growth-applied-delivery-package-c-live-auth-integration-v2';
let js=read(old,'dedicated-fixture.mjs','c5f6fc586053bc62a579c02f969ea2565c1c4fb02f52b0347c1e7bfca5ac8dee');
js=one(js,"import {fixture as controlFixture} from '../growth-applied-delivery-package-b-coinstall-v2/fixture-signatures.mjs';","import {fixture as controlFixture} from './fixture-signatures.mjs';");
js=one(js,"import {readFileSync} from 'node:fs';","import {readFileSync,writeFileSync} from 'node:fs';");js=one(js,"import {createDedicatedTransport} from './transport.mjs';",`import {createDedicatedTransport} from '../${old}/transport.mjs';\nimport {seedLiveActors} from './seed-live-actors.mjs';\nimport {runLiveStages} from './live-stages.mjs';`);
js=one(js,' const change= randomUUID();const sr=await writer.stop(',` // Preserve old B history and append only the four enrolled keys and three V4 appointment events of the new fixture.
 phase='live_auth_integration';
 const bTables=[['persona_admin.appointment_event','event_id',3],['persona_admin.appointment_operation_approval','approval_ref',3],['persona_admin.execution_appointment_evidence_v4','event_id',3],['persona_r37c_keys.key_binding','key_binding_id',4]];
 const snapB=async()=>Promise.all(bTables.map(async([table,id])=>(await pc.query('SELECT '+id+'::text AS id,to_jsonb(x) AS row FROM '+table+' x ORDER BY '+id)).rows));
 const beforeB=await snapB();let actors;try{actors=await seedLiveActors({work,port,pc,cc,f,writer,Client:DiagnosticClient});const intents=await runLiveStages({work,port,f,pin,actors,seed,configs,keysets,Client:DiagnosticClient});assert.equal(intents.length,2);assert.equal(new Set(intents).size,2);writeFileSync(work+'/c-live-intents.json',JSON.stringify(intents)+'\\n',{mode:0o600,flag:'wx'});}finally{await actors?.close()}
 const afterB=await snapB();for(const [i,[,id,delta]] of bTables.entries()){const oldRows=beforeB[i],current=new Map(afterB[i].map(r=>[r.id,r.row]));assert.equal(current.size,oldRows.length+delta,id);for(const r of oldRows)assert.deepEqual(current.get(r.id),r.row,id)}
 console.log('R37C_C_LIVE_AUTH_B_HISTORY_UNCHANGED=PASS');
 const change= randomUUID();const sr=await writer.stop(`);
let rs=read(rec,'run-recovery-fixture.sh','aa491668d7cdd2a4dcb0ff2a78d205cacc2349ecd7b742b8793427610970e96c');const setupStart=rs.indexOf('a_install reg '),setupEnd=rs.indexOf('\nnode "$rr/recovery-fixture.mjs"',setupStart);assert(setupStart>0&&setupEnd>setupStart);const setup=rs.slice(setupStart,setupEnd)+'\n';
let shell=read(old,'run-dedicated-fixture.sh','66eedfb96c3aae5e5bcbc102439af94f75961a80ccbbc9a1f1a7e1485bea18e1');
const markers=['SECOND_BOOTSTRAP_DENIED','BOOTSTRAP_REUSED','AB_ACTORS','AUTH_POSITIVE_PATH_NEGATIVE','AUTH_NORMAL_SIX_STAGES','AUTH_RECOVERY_SIX_STAGES','AUTH_HTTPS_CALLS','AUTH_B_HISTORY_UNCHANGED'].map(x=>'R37C_C_LIVE_'+(x==='AB_ACTORS'?'FIXTURE_':'')+x+'=PASS');
const provision=`# The previous B fixture logins were removed; create new single-role isolated fixture logins only.
[[ $(b_digest) == "$b_before_restart" ]]
cat >> "$work/db/pg_hba.conf" <<'C_LIVE_HBA'
hostssl r37c_registry_fixture r37c_c_live_issuer,r37c_c_live_enroll,r37c_c_live_prepare,r37c_c_live_execute 127.0.0.1/32 scram-sha-256
hostssl r37c_a_civ_fixture r37c_c_live_civ,r37c_c_live_appointment_civ 127.0.0.1/32 scram-sha-256
C_LIVE_HBA
pg_ctl -D "$work/db" reload >/dev/null
for k in issuer enroll civ prepare execute appointment_civ; do
 role=$(b_role "$k"); openssl rand -hex 24 > "$work/c-live-$k-password"; chmod 600 "$work/c-live-$k-password"; pw=$(cat "$work/c-live-$k-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]
 printf "CREATE ROLE r37c_c_live_%s LOGIN NOINHERIT PASSWORD '%s';\\nGRANT %s TO r37c_c_live_%s WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\\n" "$k" "$pw" "$role" "$k" | reg >/dev/null; unset pw
done
rr="$stage/r37c/${rec}"
${setup}live="$stage/r37c/${next}"
node "$live/live-fixture.mjs" "$work" "$port"`;
shell=one(shell,'node "$dedicated/dedicated-fixture.mjs" "$work" "$port"',provision);
shell=one(shell,'R37C_C_FIXTURE_ROUTINE=|','R37C_C_LIVE_SEED_PHASE=|R37C_C_LIVE_STAGE_PHASE=|R37C_C_FIXTURE_ROUTINE=|');
shell=one(shell,'for k in issuer dispatch peer relay; do reg -c "DROP ROLE r37c_c_test_$k;"',`for m in ${markers.join(' ')}; do grep -Fxq "$m" "$work/c-fixture.log"; echo "$m"; done
for k in issuer enroll civ prepare execute appointment_civ; do reg -c "DROP ROLE r37c_c_live_$k;" >/dev/null; rm -f -- "$work/c-live-$k-password"; done
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname LIKE 'r37c_c_live_%')") == t ]]
echo R37C_C_LIVE_AUTH_LOGINS_REMOVED=PASS
b_before_restart=$(b_digest); [[ $b_before_restart =~ ^[0-9a-f]{64}$ ]]
for k in issuer dispatch peer relay; do reg -c "DROP ROLE r37c_c_test_$k;"`);
// Counts include the original 12 stages and the 12 authenticated stages; no old test removed.
for(const [table,a,b] of [['persona_r37c_delivery.operation_receipt_v1',8,16],['persona_r37c_delivery.consumption_intent_v1',2,4],['persona_r37c_delivery.completion_attestation_v1',2,4],['persona_applied_delivery_admin.applied_delivery_approval_v1',3,5],['civilization_r37c_delivery.operation_receipt_v1',4,8],['civilization_r37c_delivery.source_attestation_v1',2,4],['persona_r37c_delivery.global_reservation_v1',16,28],['persona_r37c_delivery.global_authority_claim_v1',21,38],["persona_r37c_delivery.destination_attempt_v1 WHERE state='executed'",8,16],["civilization_r37c_delivery.destination_attempt_v1 WHERE state='executed'",4,8],['persona_r37c_delivery.permit_issue_claim_v1',16,28],['persona_r37c_delivery.permit_issue_record_v1',15,27],['persona_r37c_delivery.permit_dispatch_claim_v1',13,25]])shell=one(shell,`count(*) FROM ${table})=${a}`,`count(*) FROM ${table})=${b}`);
// Recovery-reader install was moved before writes; the frozen install/rollback test ran exactly once.
rs=one(rs,setup.trimEnd(),`[[ $(reg -At -c "SELECT to_regrole('r37c_c_fixture_p_read') IS NOT NULL AND to_regprocedure('persona_r37c_delivery.c_recovery_receipt_v1(jsonb)') IS NOT NULL") == t ]]
[[ $(a_civ -At -c "SELECT to_regrole('r37c_c_fixture_c_read') IS NOT NULL AND to_regprocedure('civilization_r37c_delivery.c_recovery_receipt_v1(jsonb)') IS NOT NULL") == t ]]
live="$stage/r37c/${next}"`);
rs=rs.replaceAll('"$rr/recovery-fixture.mjs"','"$live/live-recovery-fixture.mjs"');rs=one(rs,'for m in R37C_C_RECOVERY_TLS_EXACT_12=PASS','for m in R37C_C_LIVE_RECOVERY_TLS_EXACT_24=PASS R37C_C_RECOVERY_TLS_EXACT_12=PASS');
rs=one(rs,'grep -Fxq R37C_C_RECOVERY_READ_ONLY_FIXTURE=PASS "$work/c-recovery-restart.log"','grep -Fxq R37C_C_RECOVERY_READ_ONLY_FIXTURE=PASS "$work/c-recovery-restart.log"\ngrep -Fxq R37C_C_LIVE_RECOVERY_TLS_EXACT_24=PASS "$work/c-recovery-restart.log"');
let rj=read(rec,'recovery-fixture.mjs','ab6228076486fb1d88a2cd1d731efc494f401f902dd773a7b71617deb152516e');rj=one(rj,"from './recovery-reader.mjs'",`from '../${rec}/recovery-reader.mjs'`);rj=one(rj,"assert.equal(records[k].length,k==='persona'?8:4)","assert.equal(records[k].length,k==='persona'?16:8);const liveIds=JSON.parse(readFileSync(work+'/c-live-intents.json','utf8'));assert.equal(liveIds.length,2);assert.equal(new Set(liveIds).size,2);assert.equal(records[k].filter(r=>liveIds.includes(r.intent_id)).length,k==='persona'?8:4);assert.equal(records[k].filter(r=>!liveIds.includes(r.intent_id)).length,k==='persona'?8:4)");rj=one(rj,"console.log('R37C_C_RECOVERY_TLS_EXACT_12=PASS');","console.log('R37C_C_RECOVERY_TLS_EXACT_12=PASS');console.log('R37C_C_LIVE_RECOVERY_TLS_EXACT_24=PASS');");
for(const [name,value] of [['live-fixture.mjs',js],['run-live-fixture.sh',shell],['run-live-recovery.sh',rs],['live-recovery-fixture.mjs',rj]]){const f=new URL(name,import.meta.url);if(process.argv.includes('--check'))assert.equal(readFileSync(f,'utf8'),value);else writeFileSync(f,value)}
