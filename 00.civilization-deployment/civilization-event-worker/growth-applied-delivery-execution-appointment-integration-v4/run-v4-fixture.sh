# Source only from verified R36 isolated PG17 runner after old regression/restart.
phase=r37c_v4_appointment_storage
[[ $(psql_local -d postgres -At -c "SELECT current_setting('data_directory')||'|'||current_setting('listen_addresses')||'|'||current_setting('server_version_num')") == "$work/db|127.0.0.1|170011" ]]
v4="$stage/r37c/growth-applied-delivery-execution-appointment-storage-v4"
# Preserve existing complete R36 evidence including old appointment rows. Filter only the three new roles in the comparison query.
node - "$work/evidence.sql" "$work/r37c-old-evidence.sql" <<'R37C_OLD_EVIDENCE'
const fs=require('node:fs'),a=require('node:assert/strict');const [src,dst]=process.argv.slice(2);let s=fs.readFileSync(src,'utf8');const roles="('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor')";for(const [table,filter] of [['appointment_event','role_code'],['appointment_operation_approval',"approved_event->>'role_code'"]]){const name='persona_admin.'+table;a(s.includes(name));s=s.split(name).join(`(SELECT * FROM ${name} WHERE ${filter} NOT IN ${roles})`);}fs.writeFileSync(dst,s,{flag:'wx'});
R37C_OLD_EVIDENCE
# Snapshot old catalog (function bodies/ACL, shared table ACL/RLS, policies, user triggers, unchanged constraints, role grants).
r37c_catalog(){ psql_local -d persona_fixture -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(jsonb_build_array(p.oid,pg_get_functiondef(p.oid),p.proowner,p.proacl) ORDER BY p.oid) FROM pg_proc p WHERE p.pronamespace='persona_admin'::regnamespace AND p.proname NOT IN ('guard_execution_appointment_event_v4','require_execution_appointment_v4','prepare_execution_appointment_v4','record_execution_appointment_v4','find_execution_appointment_v4')),(SELECT jsonb_agg(jsonb_build_array(c.oid,c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity) ORDER BY c.oid) FROM pg_class c WHERE c.oid IN ('persona_admin.appointment_event'::regclass,'persona_admin.appointment_operation_approval'::regclass)),(SELECT jsonb_agg(jsonb_build_array(c.oid,pg_get_constraintdef(c.oid),c.convalidated) ORDER BY c.oid) FROM pg_constraint c WHERE c.conrelid IN ('persona_admin.appointment_event'::regclass,'persona_admin.appointment_operation_approval'::regclass) AND c.conname NOT IN ('appointment_event_role_code_v3_check','appointment_event_role_code_v4_check')),(SELECT jsonb_agg(jsonb_build_array(t.oid,pg_get_triggerdef(t.oid),t.tgenabled) ORDER BY t.oid) FROM pg_trigger t WHERE t.tgrelid IN ('persona_admin.appointment_event'::regclass,'persona_admin.appointment_operation_approval'::regclass) AND NOT t.tgisinternal AND t.tgname<>'execution_appointment_v4_guard'),(SELECT jsonb_agg(jsonb_build_array(p.oid,p.polname,p.polcmd,p.polroles,p.polqual::text,p.polwithcheck::text) ORDER BY p.oid) FROM pg_policy p WHERE p.polrelid IN ('persona_admin.appointment_event'::regclass,'persona_admin.appointment_operation_approval'::regclass)),(SELECT jsonb_agg(to_jsonb(m) ORDER BY m.oid) FROM pg_auth_members m))::text,'UTF8')),'hex');"; }
r37c_before_catalog=$(r37c_catalog); [[ $r37c_before_catalog =~ ^[a-f0-9]{64}$ ]]
r37c_old_unchanged(){ [[ $(r37c_catalog) == "$r37c_before_catalog" && $(psql_local -d persona_fixture -At -f "$work/r37c-old-evidence.sql") == "$before" && $(r36_review_digest) == "$r36_before" && $(legacy_functions postgres civilization_auth) == "$oldc" ]]; }
r37c_no_install(){ [[ $(psql_local -d persona_fixture -At -c "SELECT to_regclass('persona_admin.execution_appointment_evidence_v4') IS NULL AND to_regprocedure('persona_admin.find_execution_appointment_v4(uuid,text,uuid,text,text)') IS NULL AND EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='persona_admin.appointment_event'::regclass AND conname='appointment_event_role_code_v3_check' AND convalidated)") == t ]]; }
r37c_old_unchanged; r37c_no_install
if psql_local -d persona_fixture -c 'SET ROLE persona_admin_storage_owner_v1' -f "$v4/persona-execution-appointment-storage.sql" > "$work/r37c-denied.log" 2>&1; then echo R37C_V4_INSTALL_BYPASS; exit 1; fi
grep -q R37C_APPOINTMENT_INSTALL_DENIED "$work/r37c-denied.log"
r37c_old_unchanged; r37c_no_install; echo R37C_V4_UNAPPROVED_INSTALL_DENIED=PASS
sed '$s/^COMMIT;$/ROLLBACK;/' "$v4/persona-execution-appointment-storage.sql" > "$work/r37c-rollback.sql"
[[ $(tail -n1 "$work/r37c-rollback.sql") == 'ROLLBACK;' ]]
# Print only catalog hashes (never evidence bodies).
psql_local -d persona_fixture -At -c "SELECT 'R37C_V4_BASELINE_BODY='||p.oid::regprocedure::text||'|'||md5(p.prosrc) FROM pg_proc p WHERE p.oid IN ('persona_admin.find_unrevoked_appointment_v1(uuid,text,uuid,text)'::regprocedure,'persona_admin.record_appointment_event_v1(jsonb)'::regprocedure,'persona_admin.record_applied_delivery_appointment_v3(jsonb)'::regprocedure,'persona_admin.record_resolution_appointment_v2(jsonb)'::regprocedure,'integration.private_verify_persona_session_v1(jsonb)'::regprocedure) ORDER BY p.oid::regprocedure::text"
psql_local -d persona_fixture -c 'SET ROLE persona_admin_storage_owner_v1' -c "SET persona_admin.execution_appointment_storage_install_approved='yes'" -f "$work/r37c-rollback.sql"
r37c_old_unchanged; r37c_no_install; echo R37C_V4_INSTALL_ROLLBACK=PASS
psql_local -d persona_fixture -c 'SET ROLE persona_admin_storage_owner_v1' -c "SET persona_admin.execution_appointment_storage_install_approved='yes'" -f "$v4/persona-execution-appointment-storage.sql"
r37c_old_unchanged
psql_local -d persona_fixture -c 'SET ROLE persona_admin_storage_owner_v1' -c "SET persona_admin.execution_appointment_storage_test_approved='yes'" -f "$v4/verify-appointment-storage.sql" > "$work/r37c-verify.log" 2>&1 || { cat "$work/r37c-verify.log"; exit 1; }
grep -q R37C_V4_CATALOG_AND_UNGUARDED_INSERT_DENIED=PASS "$work/r37c-verify.log"
echo R37C_V4_CATALOG_AND_UNGUARDED_INSERT_DENIED=PASS
node "$stage/r37c/owner-fixture.mjs" "$work" "$port" | tee "$work/r37c-results.txt"
grep -Fxq R37C_V4_OWNER_FIXTURE_PASS=12 "$work/r37c-results.txt"
r37c_old_unchanged; echo R37C_V4_OLD_ROWS_ACL=PASS
r37c_evidence(){ psql_local -d persona_fixture -At -c "SET timezone='UTC'; SELECT CASE WHEN (SELECT count(*) FROM persona_admin.execution_appointment_evidence_v4)=6 AND (SELECT count(*) FROM persona_admin.appointment_event WHERE role_code IN ('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor'))=6 AND (SELECT count(*) FROM persona_admin.appointment_operation_approval WHERE approved_event->>'role_code' IN ('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor'))=6 THEN encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(s) ORDER BY event_id) FROM persona_admin.execution_appointment_evidence_v4 s),(SELECT jsonb_agg(to_jsonb(e) ORDER BY e.event_id) FROM persona_admin.appointment_event e JOIN persona_admin.execution_appointment_evidence_v4 s USING(event_id)),(SELECT jsonb_agg(to_jsonb(a) ORDER BY a.approval_ref) FROM persona_admin.appointment_operation_approval a JOIN persona_admin.execution_appointment_evidence_v4 s USING(approval_ref)))::text,'UTF8')),'hex') ELSE 'INVALID' END;"; }
r37c_after=$(r37c_evidence); [[ $r37c_after =~ ^[a-f0-9]{64}$ ]]
pg_ctl -D "$work/db" -m fast -w stop
pg_ctl -D "$work/db" -l "$work/server.log" -w start
r37c_old_unchanged; [[ $(r37c_evidence) == "$r37c_after" ]]
echo R37C_V4_RESTART_EXACT=PASS
echo R37C_V4_SCOPE=ISOLATED_OWNER_STORAGE_ONLY
echo R37C_V4_RUNTIME_AUTH=NOT_RUN
