import {readFileSync,writeFileSync} from 'node:fs';import {createHash} from 'node:crypto';import assert from 'node:assert/strict';
let s=readFileSync(new URL('../growth-applied-delivery-package-c-owner-integration-v2/run-c-fixture.sh',import.meta.url),'utf8');assert.equal(createHash('sha256').update(s).digest('hex'),'392c649339ede836f2d3aeb77b05fa57342bd28de17ba1d7041262229bd1a83f');const one=(a,b)=>{assert.equal(s.split(a).length,2,a.slice(0,100));s=s.replace(a,()=>b)};
one('echo R37C_C_OWNER_ACL=PASS\n',`echo R37C_C_OWNER_ACL=PASS
phase=r37c_package_c_fenced_owner
rg="$stage/r37c/growth-applied-delivery-package-c-global-reservation-v1"
ff="$stage/r37c/growth-applied-delivery-package-c-destination-fence-v1"
fixt="$stage/r37c/growth-applied-delivery-package-c-fenced-owner-integration-v1"
[[ $(reg -At -c 'SELECT NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.operation_receipt_v1)') == t && $(a_civ -At -c 'SELECT NOT EXISTS(SELECT 1 FROM civilization_r37c_delivery.operation_receipt_v1)') == t ]]
a_install reg "$rg/persona-global-reservation.sql" persona.r37c_c_global_reservation_install_approved "SELECT to_regclass('persona_r37c_delivery.global_reservation_v1') IS NULL AND to_regclass('persona_r37c_delivery.global_authority_claim_v1') IS NULL" R37C_C_GLOBAL_INSTALL_DENIED
a_install reg "$ff/persona-destination-fence.sql" persona.r37c_c_destination_fence_install_approved "SELECT to_regclass('persona_r37c_delivery.destination_fence_event_v1') IS NULL AND to_regclass('persona_r37c_delivery.destination_attempt_v1') IS NULL" R37C_C_FENCE_INSTALL_DENIED
a_install a_civ "$ff/civilization-destination-fence.sql" civilization.r37c_c_destination_fence_install_approved "SELECT to_regclass('civilization_r37c_delivery.destination_fence_event_v1') IS NULL AND to_regclass('civilization_r37c_delivery.destination_attempt_v1') IS NULL" R37C_C_FENCE_INSTALL_DENIED
echo R37C_C_FENCED_INSTALL_GATES_ROLLBACK=PASS
`);
one('node "$cfixture/owner-db-fixture.mjs"', 'node "$fixt/fenced-owner-fixture.mjs"');
one('R37C_C_STOP_DENIED=PASS; do grep', 'R37C_C_STOP_DENIED=PASS R37C_C_FENCED_ACTIVATION=PASS R37C_C_FENCED_UNCOMMITTED_DENIED=PASS R37C_C_FENCED_RAW_DENIED=PASS R37C_C_FENCED_GLOBAL_DUPLICATE=PASS R37C_C_FENCED_NONEXECUTION=PASS R37C_C_FENCED_STOP_BOTH=PASS; do grep');
one('pd=$(c_p_digest); cdig=$(c_c_digest);',`[[ $(reg -At -c "SELECT (SELECT count(*) FROM persona_r37c_delivery.global_reservation_v1)=13 AND (SELECT count(*) FROM persona_r37c_delivery.global_authority_claim_v1)=18 AND (SELECT count(*) FROM persona_r37c_delivery.destination_attempt_v1 WHERE state='executed')=8 AND (SELECT count(*) FROM persona_r37c_delivery.destination_attempt_v1 WHERE state='nonexecution')=1 AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.operation_receipt_v1 r LEFT JOIN persona_r37c_delivery.destination_attempt_v1 a USING(operation_id) WHERE a.operation_id IS NULL OR a.state<>'executed' OR a.writer_xid<>r.writer_xid)") == t ]]
[[ $(a_civ -At -c "SELECT (SELECT count(*) FROM civilization_r37c_delivery.destination_attempt_v1 WHERE state='executed')=4 AND NOT EXISTS(SELECT 1 FROM civilization_r37c_delivery.operation_receipt_v1 r LEFT JOIN civilization_r37c_delivery.destination_attempt_v1 a USING(operation_id) WHERE a.operation_id IS NULL OR a.state<>'executed' OR a.writer_xid<>r.writer_xid)") == t ]]
echo R37C_C_FENCED_RECEIPT_LINKS=PASS
fence_digest(){ local db=$1 side=$2; "$db" -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM \${side}_r37c_delivery.destination_attempt_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY revision) FROM \${side}_r37c_delivery.destination_fence_event_v1 x))::text,'UTF8')),'hex');"; }
reservation_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM persona_r37c_delivery.global_reservation_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY claim_id) FROM persona_r37c_delivery.global_authority_claim_v1 x))::text,'UTF8')),'hex');"; }
fpa=$(fence_digest reg persona); fca=$(fence_digest a_civ civilization); fra=$(reservation_digest); [[ $fpa =~ ^[0-9a-f]{64}$ && $fca =~ ^[0-9a-f]{64}$ && $fra =~ ^[0-9a-f]{64}$ ]]
pd=$(c_p_digest); cdig=$(c_c_digest);`);
one('echo R37C_C_RESTART_EXACT=PASS\n',`echo R37C_C_RESTART_EXACT=PASS
[[ $(fence_digest reg persona) == "$fpa" && $(fence_digest a_civ civilization) == "$fca" && $(reservation_digest) == "$fra" ]]
echo R37C_C_FENCED_RESTART_EXACT=PASS
`);
if(process.argv[1]?.endsWith('derive-fenced-shell.mjs')&&process.argv[2])writeFileSync(process.argv[2],s);export const generatedShell=s;
