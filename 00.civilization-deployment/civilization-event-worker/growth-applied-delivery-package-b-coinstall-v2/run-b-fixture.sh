# Only sourced after Package A in the fresh isolated registry cluster.
phase=r37c_package_b
bdir="$stage/r37c/growth-applied-delivery-package-b-v1"
bkey="$stage/r37c/growth-applied-delivery-package-b-key-boundary-v1"
bfixture="$stage/r37c/growth-applied-delivery-package-b-coinstall-v2"
v4="$stage/r37c/growth-applied-delivery-execution-appointment-storage-v4/persona-execution-appointment-storage.sql"
[[ $(reg -At -c "SELECT current_database()||'|'||current_setting('data_directory')||'|'||current_setting('server_version_num')||'|'||(inet_server_addr() IS NULL)::text") == "r37c_registry_fixture|$work/db|170011|true" ]]
[[ $(reg -At -c "SELECT to_regnamespace('persona_admin') IS NULL AND to_regclass('persona_r37c_keys.key_binding') IS NOT NULL AND to_regnamespace('persona_r37c_control') IS NOT NULL") == t ]]
# Reuse exact prior D2/R11B/R31 SQL in the registry DB, not the other cluster.
for r in persona_admin_storage_owner_v1 d2_persona_bootstrap_executor_v1 d2_persona_approval_registrar_v1 d2_persona_appointment_executor_v1 d23b_resolution_appoint_registrar_v2 d23b_resolution_appoint_executor_v2 r31_applied_appoint_registrar_v3 r31_applied_appoint_executor_v3; do
 reg -c "CREATE ROLE $r NOLOGIN NOINHERIT NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION NOBYPASSRLS" >/dev/null
done
reg -c 'CREATE SCHEMA persona_admin AUTHORIZATION persona_admin_storage_owner_v1; REVOKE ALL ON SCHEMA persona_admin FROM PUBLIC; GRANT USAGE ON SCHEMA integration TO persona_admin_storage_owner_v1; GRANT EXECUTE ON FUNCTION integration.private_verify_persona_session_v1(jsonb) TO persona_admin_storage_owner_v1;' >/dev/null
b_owner_install(){ local file=$1 gate=$2; reg -c 'SET ROLE persona_admin_storage_owner_v1' -c "SET $gate='yes'" -f "$file" -c 'RESET ROLE' > "$work/b-install.log" 2>&1 || { echo R37C_B_LEGACY_INSTALL_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/b-install.log" | tail -5 | cut -c1-240; return 1; }; }
b_owner_install "$d23/appointment-storage.sql" persona_admin.storage_install_approved
b_owner_install "$d23/persona-appointment.sql" persona_admin.normal_appointment_install_approved
b_owner_install "$stage/r11b/persona-resolution-appointment.sql" persona_admin.resolution_appointment_install_approved
b_owner_install "$stage/r31/persona-applied-appointment.sql" persona_admin.applied_delivery_appointment_install_approved
b_legacy(){ reg -At -c "SELECT encode(sha256(convert_to(string_agg(jsonb_build_array(p.oid::regprocedure::text,pg_get_functiondef(p.oid),p.proowner::regrole::text,p.proacl::text)::text,E'\n' ORDER BY p.oid::regprocedure::text),'UTF8')),'hex') FROM pg_proc p WHERE p.pronamespace='persona_admin'::regnamespace AND p.proname !~ '(^b_|_v4$)'"; }
b_before=$(b_legacy); [[ $b_before =~ ^[0-9a-f]{64}$ ]]
if reg -c 'SET ROLE persona_admin_storage_owner_v1' -f "$v4" > "$work/b-denied.log" 2>&1; then echo R37C_B_V4_INSTALL_BYPASS; exit 1; fi
grep -Fq R37C_APPOINTMENT_INSTALL_DENIED "$work/b-denied.log"
sed '$s/^COMMIT;$/ROLLBACK;/' "$v4" > "$work/b-v4-rollback.sql"
b_owner_install "$work/b-v4-rollback.sql" persona_admin.execution_appointment_storage_install_approved
[[ $(reg -At -c "SELECT to_regclass('persona_admin.execution_appointment_evidence_v4') IS NULL") == t ]]
b_owner_install "$v4" persona_admin.execution_appointment_storage_install_approved
[[ $(b_legacy) == "$b_before" ]]
echo R37C_B_COINSTALL_V1_V4=PASS
# A's install helper verifies denied, rollback and approved paths with absent-object assertions.
a_install reg "$bkey/persona-key-read.sql" personaos.r37c_b_key_read_install_approved "SELECT to_regprocedure('persona_r37c_keys.read_v4_key_boundary_v1(text,text,text,text,text,uuid,text,uuid,boolean)') IS NULL" R37C_B_READ_INSTALL_DENIED
a_install reg "$bdir/persona-appointment.sql" personaos.r37c_b_install_approved "SELECT to_regrole('r37c_b_prepare_v1') IS NULL AND to_regrole('r37c_b_execute_v1') IS NULL" R37C_B_INSTALL_DENIED
a_install a_civ "$bdir/civ-appointment.sql" civilization.r37c_b_install_approved "SELECT to_regrole('r37c_b_civ_reader_v1') IS NULL" R37C_B_CIV_INSTALL_DENIED
a_install reg "$bdir/execution-read.sql" personaos.r37c_b_execution_read_install_approved "SELECT to_regprocedure('persona_admin.b_read_active_execution_v1(text,text,text,text,uuid,text,uuid,uuid)') IS NULL" R37C_B_EXEC_INSTALL_DENIED
b_r2_meta(){ reg -At -c "SELECT encode(sha256(convert_to((to_jsonb(p)-'prosrc')::text,'UTF8')),'hex') FROM pg_proc p WHERE p.oid='persona_admin.b_checked_v1(jsonb,jsonb,bytea,bytea,jsonb,text)'::regprocedure"; }
b_r2_before=$(b_r2_meta); [[ $b_r2_before =~ ^[0-9a-f]{64}$ ]]
reg -f "$bfixture/revocation-repro.sql" > "$work/b-r2-repro.log" 2>&1 || { echo R37C_B_R2_REPRO_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/b-r2-repro.log" | tail -5 | cut -c1-240; exit 1; }
a_install reg "$bfixture/revocation-fix.sql" personaos.r37c_b_revocation_fix_approved "SELECT md5(prosrc)='6e25f851898cb507f6125cc338bd2861' FROM pg_proc WHERE oid='persona_admin.b_checked_v1(jsonb,jsonb,bytea,bytea,jsonb,text)'::regprocedure" R37C_B_R2_INSTALL_DENIED
[[ $(reg -At -c "SELECT md5(prosrc)='aa8ea02f4ab872d61c02fcba2563d3f1' FROM pg_proc WHERE oid='persona_admin.b_checked_v1(jsonb,jsonb,bytea,bytea,jsonb,text)'::regprocedure") == t ]]
[[ $(b_r2_meta) == "$b_r2_before" ]]
echo R37C_B_REVOCATION_FIX=PASS
echo R37C_B_INSTALL_GATES_ROLLBACK=PASS
[[ $(b_legacy) == "$b_before" ]]
echo R37C_B_LEGACY_FUNCTIONS=PASS
cat >> "$work/db/pg_hba.conf" <<'B_HBA'
hostssl r37c_registry_fixture r37c_b_fixture_control,r37c_b_fixture_issuer,r37c_b_fixture_enroll,r37c_b_fixture_revoke,r37c_b_fixture_prepare,r37c_b_fixture_execute 127.0.0.1/32 scram-sha-256
hostssl r37c_a_civ_fixture r37c_b_fixture_civ,r37c_b_fixture_appointment_civ 127.0.0.1/32 scram-sha-256
B_HBA
pg_ctl -D "$work/db" reload >/dev/null
b_role(){ case "$1" in control) echo r37c_a_control_writer_v1;; issuer) echo r37c_a_management_issuer_v1;; enroll|revoke) echo "r37c_${1}_cap_v1";; civ) echo r37c_a_civ_reader_v1;; prepare|execute) echo "r37c_b_${1}_v1";; appointment_civ) echo r37c_b_civ_reader_v1;; *) return 1;; esac; }
for k in control issuer enroll revoke civ prepare execute appointment_civ; do
 role=$(b_role "$k"); openssl rand -hex 24 > "$work/b-$k-password"; chmod 600 "$work/b-$k-password"; pw=$(cat "$work/b-$k-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]
 printf "CREATE ROLE r37c_b_fixture_%s LOGIN NOINHERIT PASSWORD '%s';\nGRANT %s TO r37c_b_fixture_%s WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\n" "$k" "$pw" "$role" "$k" | reg >/dev/null; unset pw
done
node "$bfixture/b-fixture.mjs" "$work" "$port" > "$work/b-fixture.log" 2>&1 || { echo R37C_B_FIXTURE_FAILED; grep -E '^(R37C_B_[A-Z_]+=PASS|R37C_B_FAILURE_PHASE=|R37C_B_DB_ROUTINE=|R37C_A_DB_SQLSTATE=|R37C_A_FAILURE_PHASE=|AssertionError|[Ee]rror:|[[:space:]]*actual:|[[:space:]]*expected:)' "$work/b-fixture.log" | tail -24 | cut -c1-240; exit 1; }
for m in R37C_B_ALL_ROLES=PASS R37C_B_ACTIVE_EXECUTION_READ=PASS R37C_B_AUTH_NEGATIVE=PASS R37C_B_HISTORICAL_REVOKE=PASS R37C_B_ROLE_REVOCATION=PASS R37C_B_RUNTIME_ACL=PASS R37C_B_POSTWRITE_AUTH_ROLLBACK=PASS R37C_B_WRITE_FIRST_STOP=PASS R37C_B_STOP_DENIED=PASS; do grep -Fxq "$m" "$work/b-fixture.log"; echo "$m"; done
for k in control issuer enroll revoke civ prepare execute appointment_civ; do role=$(b_role "$k"); reg -c "REVOKE $role FROM r37c_b_fixture_$k; DROP ROLE r37c_b_fixture_$k;" >/dev/null; rm -f -- "$work/b-$k-password"; done
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname LIKE 'r37c_b_fixture_%')") == t ]]
echo R37C_B_FIXTURE_LOGINS_REMOVED=PASS
b_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(a) ORDER BY event_id) FROM persona_admin.appointment_event a),(SELECT jsonb_agg(to_jsonb(a) ORDER BY approval_ref) FROM persona_admin.appointment_operation_approval a),(SELECT jsonb_agg(to_jsonb(a) ORDER BY event_id) FROM persona_admin.execution_appointment_evidence_v4 a),(SELECT jsonb_agg(to_jsonb(a) ORDER BY key_binding_id) FROM persona_r37c_keys.key_binding a))::text,'UTF8')),'hex')"; }
# Four V4 grants, three V4 revocations, one legacy bootstrap. Require positive persisted evidence.
[[ $(reg -At -c "SELECT (SELECT count(*) FROM persona_admin.execution_appointment_evidence_v4)=7 AND (SELECT count(*) FROM persona_admin.appointment_event)=8 AND (SELECT count(*) FROM persona_admin.appointment_operation_approval)=7") == t ]]
b_before_restart=$(b_digest); [[ $b_before_restart =~ ^[0-9a-f]{64}$ ]]
pg_ctl -D "$work/db" -m fast -w stop
pg_ctl -D "$work/db" -l "$work/registry-server.log" -w start
[[ $(b_digest) == "$b_before_restart" ]]
[[ $(b_legacy) == "$b_before" ]]
[[ $(b_r2_meta) == "$b_r2_before" ]]
[[ $(reg -At -c "SELECT md5(prosrc)='aa8ea02f4ab872d61c02fcba2563d3f1' FROM pg_proc WHERE oid='persona_admin.b_checked_v1(jsonb,jsonb,bytea,bytea,jsonb,text)'::regprocedure") == t ]]
echo R37C_B_RESTART_EXACT=PASS
