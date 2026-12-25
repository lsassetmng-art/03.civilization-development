import {readFileSync,writeFileSync} from 'node:fs';import assert from 'node:assert/strict';import {createHash} from 'node:crypto';
let s=readFileSync(new URL('../growth-applied-delivery-package-c-fenced-owner-integration-v1/run-fenced-fixture.sh',import.meta.url),'utf8');
assert.equal(createHash('sha256').update(s).digest('hex'),'ed278f023feac36636f0545a28108a4029bf47d16d50ee49fc19d7b1f444874b');
const one=(a,b)=>{assert.equal(s.split(a).length,2,a.slice(0,100));s=s.replace(a,()=>b)};
one('echo R37C_C_FENCED_INSTALL_GATES_ROLLBACK=PASS\n',`echo R37C_C_FENCED_INSTALL_GATES_ROLLBACK=PASS
ip="$stage/r37c/growth-applied-delivery-package-c-permit-issuance-v1"
a_install reg "$ip/persona-permit-issuance.sql" persona.r37c_c_permit_issuance_install_approved "SELECT to_regclass('persona_r37c_delivery.permit_issue_claim_v1') IS NULL AND to_regclass('persona_r37c_delivery.permit_issue_record_v1') IS NULL AND to_regclass('persona_r37c_delivery.permit_dispatch_claim_v1') IS NULL" R37C_C_ISSUE_INSTALL_DENIED
echo R37C_C_DURABLE_INSTALL_GATES_ROLLBACK=PASS
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='persona_r37c_delivery_owner_v1'::regrole OR member='persona_r37c_delivery_owner_v1'::regrole) AND NOT has_function_privilege('r37c_b_execute_v1','persona_r37c_delivery.claim_permit_dispatch_v1(jsonb,jsonb)','EXECUTE') AND NOT has_function_privilege('r37c_a_management_issuer_v1','persona_r37c_delivery.record_permit_issue_v1(jsonb,jsonb)','EXECUTE') AND NOT has_table_privilege('r37c_b_execute_v1','persona_r37c_delivery.permit_issue_record_v1','SELECT,INSERT,UPDATE,DELETE,TRUNCATE')") == t ]]
echo R37C_C_DURABLE_OWNER_ACL=PASS
`);
one('fixt="$stage/r37c/growth-applied-delivery-package-c-fenced-owner-integration-v1"','fixt="$stage/r37c/growth-applied-delivery-package-c-durable-owner-integration-v1"');
one('$fixt/fenced-owner-fixture.mjs','$fixt/durable-fixture.mjs');
one('R37C_C_FENCED_STOP_BOTH=PASS; do','R37C_C_FENCED_STOP_BOTH=PASS R37C_C_DURABLE_CONCURRENT_ISSUE=PASS R37C_C_DURABLE_ACK_LOSS_OBSERVED=PASS R37C_C_DURABLE_SIX_STAGES=PASS R37C_C_DURABLE_DUPLICATE_DENIED=PASS R37C_C_DURABLE_CLAIM_ACK_LOST_HOLD=PASS R37C_C_DURABLE_ISSUE_ACK_LOST_HOLD=PASS R37C_C_DURABLE_ADMISSION_ACK_LOST_HOLD=PASS; do');
one('echo R37C_C_FENCED_RECEIPT_LINKS=PASS\n',`echo R37C_C_FENCED_RECEIPT_LINKS=PASS
[[ $(reg -At -c "SELECT (SELECT count(*) FROM persona_r37c_delivery.permit_issue_claim_v1)=16 AND (SELECT count(*) FROM persona_r37c_delivery.permit_issue_record_v1)=15 AND (SELECT count(*) FROM persona_r37c_delivery.permit_dispatch_claim_v1)=13 AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.permit_issue_claim_v1 c JOIN persona_r37c_delivery.permit_issue_record_v1 i USING(operation_id) WHERE c.writer_xid=i.writer_xid OR c.body IS DISTINCT FROM i.proof->'body') AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.permit_dispatch_claim_v1 d JOIN persona_r37c_delivery.permit_issue_record_v1 i USING(operation_id) WHERE d.writer_xid=i.writer_xid OR d.signed_sha256<>i.signed_sha256)") == t ]]
lost=$(sed -n 's/^R37C_C_DURABLE_ADMISSION_LOST_ID=//p' "$work/c-fixture.log"); [[ $lost =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]]
[[ $(reg -At -c "SELECT EXISTS(SELECT 1 FROM persona_r37c_delivery.permit_dispatch_claim_v1 WHERE operation_id='$lost'::uuid) AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.destination_attempt_v1 WHERE operation_id='$lost'::uuid)") == t ]]
[[ $(a_civ -At -c "SELECT NOT EXISTS(SELECT 1 FROM civilization_r37c_delivery.destination_attempt_v1 WHERE operation_id='$lost'::uuid)") == t ]]
for side in persona civilization; do
 reg -At -c "SELECT d.operation_id::text||'|'||d.signed_sha256 FROM persona_r37c_delivery.permit_dispatch_claim_v1 d JOIN persona_r37c_delivery.permit_issue_record_v1 i USING(operation_id) WHERE i.proof->'body'->>'destination'='$side' AND d.operation_id<>'$lost'::uuid ORDER BY d.operation_id" > "$work/durable-$side-ledger"
 db=reg; [[ $side == persona ]] || db=a_civ
 "$db" -At -c "SELECT operation_id::text||'|'||permit_sha256 FROM \${side}_r37c_delivery.destination_attempt_v1 WHERE state='executed' ORDER BY operation_id" > "$work/durable-$side-receipts"
 cmp -s "$work/durable-$side-ledger" "$work/durable-$side-receipts"
done
echo R37C_C_DURABLE_LEDGER_LINKS=PASS
issue_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM persona_r37c_delivery.permit_issue_claim_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM persona_r37c_delivery.permit_issue_record_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM persona_r37c_delivery.permit_dispatch_claim_v1 x))::text,'UTF8')),'hex');"; }
issue_before=$(issue_digest); [[ $issue_before =~ ^[0-9a-f]{64}$ ]]
`);
one('echo R37C_C_FENCED_RESTART_EXACT=PASS\n',`echo R37C_C_FENCED_RESTART_EXACT=PASS
[[ $(issue_digest) == "$issue_before" ]]
echo R37C_C_DURABLE_RESTART_EXACT=PASS
`);
one('global_reservation_v1)=13 AND (SELECT count(*) FROM persona_r37c_delivery.global_authority_claim_v1)=18','global_reservation_v1)=16 AND (SELECT count(*) FROM persona_r37c_delivery.global_authority_claim_v1)=21');
one('R37C_C_FIXTURE_ROUTINE=|AssertionError','R37C_C_FIXTURE_ROUTINE=|R37C_C_DURABLE_DB_SQLSTATE=|AssertionError');
if(process.argv[2])writeFileSync(process.argv[2],s);
