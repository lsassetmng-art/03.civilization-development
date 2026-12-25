# Sourced only in B's disposable PG17 cluster; never production.
phase=r37c_package_c_owner
cdir="$stage/r37c/growth-applied-delivery-package-c-storage-v2"
cfixture="$stage/r37c/growth-applied-delivery-package-c-owner-integration-v2"
[[ $(reg -At -c "SELECT current_database()||'|'||current_setting('data_directory')||'|'||current_setting('server_version_num')||'|'||(inet_server_addr() IS NULL)::text") == "r37c_registry_fixture|$work/db|170011|true" ]]
[[ $(reg -At -c "SELECT to_regnamespace('persona_applied_delivery_admin') IS NULL AND to_regrole('persona_applied_delivery_storage_owner_v1') IS NULL AND to_regnamespace('persona_admin') IS NOT NULL AND to_regnamespace('persona_r37c_control') IS NOT NULL") == t ]]
reg -c 'CREATE ROLE persona_applied_delivery_storage_owner_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS; CREATE SCHEMA persona_applied_delivery_admin AUTHORIZATION persona_applied_delivery_storage_owner_v1; REVOKE ALL ON SCHEMA persona_applied_delivery_admin FROM PUBLIC;' >/dev/null
c_owner_install(){ local file=$1 gate=$2; reg -c 'SET ROLE persona_applied_delivery_storage_owner_v1' -c "SET $gate='yes'" -f "$file" -c 'RESET ROLE' > "$work/c-sealed-install.log" 2>&1 || { echo R37C_C_SEALED_INSTALL_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/c-sealed-install.log" | tail -5 | cut -c1-240; return 1; }; }
c_owner_install "$cfixture/review-approval-storage.sql" persona_admin.applied_delivery_storage_install_approved
c_owner_install "$cfixture/sealed-storage-migration.sql" persona_admin.applied_delivery_sealed_storage_install_approved
echo R37C_C_SEALED_COINSTALL=PASS
# Frozen R1 exact migration must reproduce the parser failure; its transaction must vanish.
if reg -v VERBOSITY=verbose -c "SET persona.r37c_c_storage_install_approved='yes'" -f "$cfixture/r1-persona-storage.sql" > "$work/c-r1-repro.log" 2>&1; then
 echo R37C_C_R1_UNEXPECTED_SUCCESS; exit 1
fi
if ! grep -Eq 'ERROR: *42601: syntax error at end of input' "$work/c-r1-repro.log"; then
 echo R37C_C_R1_REPRO_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/c-r1-repro.log" | tail -6 | cut -c1-240; exit 1
fi
[[ $(reg -At -c "SELECT to_regnamespace('persona_r37c_delivery') IS NULL AND to_regrole('persona_r37c_delivery_owner_v1') IS NULL AND to_regprocedure('persona_applied_delivery_admin.c_read_sealed_approval_v1(uuid)') IS NULL") == t ]]
echo R37C_C_PRIOR_SYNTAX_REPRO_ROLLBACK=PASS
# Retain frozen original review/approval trigger/function bodies, rows and policies; new grants are narrow.
c_sealed_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(jsonb_build_array(p.oid::regprocedure::text,p.prosrc,p.proowner,p.proacl,p.proconfig,p.prosecdef) ORDER BY p.oid) FROM pg_proc p WHERE p.pronamespace='persona_applied_delivery_admin'::regnamespace AND p.proname<>'c_read_sealed_approval_v1'),(SELECT jsonb_agg(jsonb_build_array(t.oid,pg_get_triggerdef(t.oid)) ORDER BY t.oid) FROM pg_trigger t WHERE t.tgrelid IN ('persona_applied_delivery_admin.applied_delivery_review_v1'::regclass,'persona_applied_delivery_admin.applied_delivery_approval_v1'::regclass) AND NOT t.tgisinternal),(SELECT jsonb_agg(jsonb_build_array(p.oid,p.polname,p.polroles,p.polcmd,p.polqual::text,p.polwithcheck::text) ORDER BY p.oid) FROM pg_policy p WHERE p.polrelid IN ('persona_applied_delivery_admin.applied_delivery_review_v1'::regclass,'persona_applied_delivery_admin.applied_delivery_approval_v1'::regclass)))::text,'UTF8')),'hex');"; }
c_prior=$(c_sealed_digest); [[ $c_prior =~ ^[0-9a-f]{64}$ ]]
echo R37C_C_INSTALL_PERSONA=START
a_install reg "$cdir/persona-storage.sql" persona.r37c_c_storage_install_approved "SELECT to_regnamespace('persona_r37c_delivery') IS NULL AND to_regrole('persona_r37c_delivery_owner_v1') IS NULL AND to_regprocedure('persona_applied_delivery_admin.c_read_sealed_approval_v1(uuid)') IS NULL" R37C_C_INSTALL_DENIED
echo R37C_C_INSTALL_CIVILIZATION=START
a_install a_civ "$cdir/civilization-storage.sql" civilization.r37c_c_storage_install_approved "SELECT to_regnamespace('civilization_r37c_delivery') IS NULL AND to_regrole('civilization_r37c_delivery_owner_v1') IS NULL" R37C_C_INSTALL_DENIED
[[ $(c_sealed_digest) == "$c_prior" ]]
echo R37C_C_INSTALL_GATES_ROLLBACK=PASS
[[ $(reg -At -c "SELECT NOT has_table_privilege('persona_r37c_delivery_owner_v1','persona_applied_delivery_admin.applied_delivery_approval_v1','SELECT,INSERT,UPDATE,DELETE,TRUNCATE') AND has_column_privilege('persona_r37c_delivery_owner_v1','persona_applied_delivery_admin.applied_delivery_approval_v1','approval_id','REFERENCES') AND NOT has_function_privilege('r37c_b_prepare_v1','persona_r37c_delivery.record_stage_v1(jsonb)','EXECUTE') AND NOT has_function_privilege('r37c_b_execute_v1','persona_r37c_delivery.record_stage_v1(jsonb)','EXECUTE') AND NOT has_function_privilege('r37c_b_prepare_v1','persona_applied_delivery_admin.c_read_sealed_approval_v1(uuid)','EXECUTE') AND NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='persona_r37c_delivery_owner_v1' AND rolcanlogin)") == t ]]
[[ $(a_civ -At -c "SELECT NOT has_function_privilege('r37c_b_civ_reader_v1','civilization_r37c_delivery.record_stage_v1(jsonb)','EXECUTE') AND NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='civilization_r37c_delivery_owner_v1' AND rolcanlogin)") == t ]]
echo R37C_C_OWNER_ACL=PASS
cat >> "$work/db/pg_hba.conf" <<'C_HBA'
hostssl r37c_registry_fixture r37c_c_fixture_control 127.0.0.1/32 scram-sha-256
C_HBA
pg_ctl -D "$work/db" reload >/dev/null
openssl rand -hex 24 > "$work/c-control-password"; chmod 600 "$work/c-control-password"; pw=$(cat "$work/c-control-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]
printf "CREATE ROLE r37c_c_fixture_control LOGIN NOINHERIT PASSWORD '%s';\nGRANT r37c_a_control_writer_v1 TO r37c_c_fixture_control WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\n" "$pw" | reg >/dev/null; unset pw
node "$cfixture/owner-db-fixture.mjs" "$work" "$port" > "$work/c-fixture.log" 2>&1 || { echo R37C_C_FIXTURE_FAILED; grep -E '^(R37C_C_[A-Z_]+=PASS|R37C_C_FIXTURE_PHASE=|R37C_C_FIXTURE_ROUTINE=|AssertionError|[Ee]rror:|[[:space:]]*actual:|[[:space:]]*expected:)' "$work/c-fixture.log" | tail -24 | cut -c1-240; exit 1; }
for m in R37C_C_CONTROL_FIXTURE=PASS R37C_C_WRITE_ROLLBACK=PASS R37C_C_CONCURRENT_CONSUME=PASS R37C_C_SIX_STAGES=PASS R37C_C_EXPIRED_APPROVAL_RECOVERY=PASS R37C_C_STOP_DENIED=PASS; do grep -Fxq "$m" "$work/c-fixture.log"; echo "$m"; done
reg -c 'REVOKE r37c_a_control_writer_v1 FROM r37c_c_fixture_control; DROP ROLE r37c_c_fixture_control;' >/dev/null; rm -f -- "$work/c-control-password"
[[ $(reg -At -c "SELECT to_regrole('r37c_c_fixture_control') IS NULL") == t ]]
echo R37C_C_FIXTURE_LOGIN_REMOVED=PASS
c_p_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM persona_r37c_delivery.operation_receipt_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM persona_r37c_delivery.consumption_intent_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM persona_r37c_delivery.intent_attestation_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM persona_r37c_delivery.completion_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM persona_r37c_delivery.completion_attestation_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY approval_id) FROM persona_applied_delivery_admin.applied_delivery_approval_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY review_id) FROM persona_applied_delivery_admin.applied_delivery_review_v1 x))::text,'UTF8')),'hex');"; }
c_c_digest(){ a_civ -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM civilization_r37c_delivery.operation_receipt_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM civilization_r37c_delivery.source_receipt_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM civilization_r37c_delivery.source_attestation_v1 x))::text,'UTF8')),'hex');"; }
[[ $(reg -At -c "SELECT (SELECT count(*) FROM persona_r37c_delivery.operation_receipt_v1)=8 AND (SELECT count(*) FROM persona_r37c_delivery.consumption_intent_v1)=2 AND (SELECT count(*) FROM persona_r37c_delivery.completion_attestation_v1)=2 AND (SELECT count(*) FROM persona_applied_delivery_admin.applied_delivery_approval_v1)=3") == t ]]
[[ $(a_civ -At -c "SELECT (SELECT count(*) FROM civilization_r37c_delivery.operation_receipt_v1)=4 AND (SELECT count(*) FROM civilization_r37c_delivery.source_attestation_v1)=2") == t ]]
pd=$(c_p_digest); cdig=$(c_c_digest); [[ $pd =~ ^[0-9a-f]{64}$ && $cdig =~ ^[0-9a-f]{64}$ ]]
pg_ctl -D "$work/db" -m fast -w stop
pg_ctl -D "$work/db" -l "$work/registry-server.log" -w start
[[ $(c_p_digest) == "$pd" && $(c_c_digest) == "$cdig" && $(c_sealed_digest) == "$c_prior" && $(b_digest) == "$b_before_restart" ]]
echo R37C_C_RESTART_EXACT=PASS
