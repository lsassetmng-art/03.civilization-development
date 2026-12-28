# Sourced only in B's disposable PG17 cluster; never production.
phase=r37c_package_c_owner
cdir="$stage/r37c/growth-applied-delivery-package-c-storage-v2"
cfixture="$stage/r37c/growth-applied-delivery-package-c-owner-integration-v2"
[[ $(reg -At -c "SELECT current_database()||'|'||current_setting('data_directory')||'|'||current_setting('server_version_num')||'|'||(inet_server_addr() IS NULL)::text") == "r37c_registry_fixture|$work/d-business/persona/db|170011|true" ]]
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
phase=r37c_package_c_fenced_owner
rg="$stage/r37c/growth-applied-delivery-package-c-global-reservation-v1"
ff="$stage/r37c/growth-applied-delivery-package-c-destination-fence-v1"
fixt="$stage/r37c/growth-applied-delivery-package-c-durable-owner-integration-v1"
[[ $(reg -At -c 'SELECT NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.operation_receipt_v1)') == t && $(a_civ -At -c 'SELECT NOT EXISTS(SELECT 1 FROM civilization_r37c_delivery.operation_receipt_v1)') == t ]]
a_install reg "$rg/persona-global-reservation.sql" persona.r37c_c_global_reservation_install_approved "SELECT to_regclass('persona_r37c_delivery.global_reservation_v1') IS NULL AND to_regclass('persona_r37c_delivery.global_authority_claim_v1') IS NULL" R37C_C_GLOBAL_INSTALL_DENIED
a_install reg "$ff/persona-destination-fence.sql" persona.r37c_c_destination_fence_install_approved "SELECT to_regclass('persona_r37c_delivery.destination_fence_event_v1') IS NULL AND to_regclass('persona_r37c_delivery.destination_attempt_v1') IS NULL" R37C_C_FENCE_INSTALL_DENIED
a_install a_civ "$ff/civilization-destination-fence.sql" civilization.r37c_c_destination_fence_install_approved "SELECT to_regclass('civilization_r37c_delivery.destination_fence_event_v1') IS NULL AND to_regclass('civilization_r37c_delivery.destination_attempt_v1') IS NULL" R37C_C_FENCE_INSTALL_DENIED
echo R37C_C_FENCED_INSTALL_GATES_ROLLBACK=PASS
ip="$stage/r37c/growth-applied-delivery-package-c-permit-issuance-v1"
a_install reg "$ip/persona-permit-issuance.sql" persona.r37c_c_permit_issuance_install_approved "SELECT to_regclass('persona_r37c_delivery.permit_issue_claim_v1') IS NULL AND to_regclass('persona_r37c_delivery.permit_issue_record_v1') IS NULL AND to_regclass('persona_r37c_delivery.permit_dispatch_claim_v1') IS NULL" R37C_C_ISSUE_INSTALL_DENIED
echo R37C_C_DURABLE_INSTALL_GATES_ROLLBACK=PASS
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='persona_r37c_delivery_owner_v1'::regrole OR member='persona_r37c_delivery_owner_v1'::regrole) AND NOT has_function_privilege('r37c_b_execute_v1','persona_r37c_delivery.claim_permit_dispatch_v1(jsonb,jsonb)','EXECUTE') AND NOT has_function_privilege('r37c_a_management_issuer_v1','persona_r37c_delivery.record_permit_issue_v1(jsonb,jsonb)','EXECUTE') AND NOT has_table_privilege('r37c_b_execute_v1','persona_r37c_delivery.permit_issue_record_v1','SELECT,INSERT,UPDATE,DELETE,TRUNCATE')") == t ]]
echo R37C_C_DURABLE_OWNER_ACL=PASS
sg="$stage/r37c/growth-applied-delivery-package-d-claim-bound-signer-v1"
a_install reg "$sg/persona-signer-admission.sql" persona.r37d_signer_install_approved "SELECT to_regclass('persona_r37c_delivery.signer_admission_v1') IS NULL AND to_regrole('r37d_c_sign_persona_v1') IS NULL AND to_regrole('r37d_c_sign_civilization_v1') IS NULL" R37D_SIGNER_INSTALL_DENIED
for side in persona civilization; do
 cap="r37d_c_sign_${side}_v1"; login="r37d_c_test_sign_$side"
 [[ $(reg -At -c "SELECT NOT has_table_privilege('$cap','persona_r37c_delivery.signer_admission_v1','SELECT,INSERT,UPDATE,DELETE,TRUNCATE') AND NOT has_table_privilege('$cap','persona_r37c_delivery.permit_issue_claim_v1','SELECT,INSERT,UPDATE,DELETE,TRUNCATE') AND NOT has_function_privilege('$cap','persona_r37c_delivery.claim_permit_issue_v1(jsonb,jsonb)','EXECUTE') AND has_function_privilege('$cap','persona_r37c_delivery.signer_admit_v1(uuid,text,uuid)','EXECUTE') AND NOT has_function_privilege('r37c_b_execute_v1','persona_r37c_delivery.signer_admit_v1(uuid,text,uuid)','EXECUTE')") == t ]]
 printf '%s\n' "hostssl r37c_registry_fixture $login 127.0.0.1/32 scram-sha-256" >> "$work/d-business/persona/db/pg_hba.conf"
 openssl rand -hex 24 > "$work/d-signer-$side-password"; chmod 600 "$work/d-signer-$side-password"; pw=$(cat "$work/d-signer-$side-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]
 printf "CREATE ROLE %s LOGIN NOINHERIT NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION NOBYPASSRLS PASSWORD '%s';\nGRANT %s TO %s WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\n" "$login" "$pw" "$cap" "$login" | reg >/dev/null; unset pw
done
d_reload_both
echo R37D_SIGNER_INSTALL_ACL=PASS
printf '%s\n' 'hostssl r37c_registry_fixture r37c_c_fixture_control 127.0.0.1/32 scram-sha-256' >> "$work/d-business/persona/db/pg_hba.conf"
d_reload_both
openssl rand -hex 24 > "$work/c-control-password"; chmod 600 "$work/c-control-password"; pw=$(cat "$work/c-control-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]
printf "CREATE ROLE r37c_c_fixture_control LOGIN NOINHERIT PASSWORD '%s';\nGRANT r37c_a_control_writer_v1 TO r37c_c_fixture_control WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\n" "$pw" | reg >/dev/null; unset pw
dedicated="$stage/r37c/growth-applied-delivery-package-c-dedicated-transport-v1"
a_install reg "$dedicated/persona-dedicated-transport.sql" persona.r37c_c_dedicated_transport_install_approved "SELECT to_regrole('r37c_c_persona_issuer_v1') IS NULL AND to_regrole('r37c_c_persona_dispatch_v1') IS NULL AND to_regprocedure('persona_r37c_delivery.c_transport_lock_v1()') IS NULL" R37C_C_TRANSPORT_INSTALL_DENIED
a_install a_civ "$dedicated/civilization-dedicated-transport.sql" civilization.r37c_c_dedicated_transport_install_approved "SELECT to_regrole('r37c_c_civ_peer_v1') IS NULL AND to_regrole('r37c_c_civ_relay_v1') IS NULL AND to_regprocedure('civilization_r37c_delivery.c_transport_lock_v1()') IS NULL" R37C_C_TRANSPORT_INSTALL_DENIED
echo R37C_C_DEDICATED_INSTALL_GATES_ROLLBACK=PASS
printf '%s\n' 'hostssl r37c_registry_fixture r37c_c_test_issuer,r37c_c_test_dispatch 127.0.0.1/32 scram-sha-256' >> "$work/d-business/persona/db/pg_hba.conf"
printf '%s\n' 'hostssl r37c_a_civ_fixture r37c_c_test_peer,r37c_c_test_relay 127.0.0.1/32 scram-sha-256' >> "$work/d-business/civilization/db/pg_hba.conf"
d_reload_both
for k in issuer dispatch peer relay; do
 case $k in issuer) cap=r37c_c_persona_issuer_v1;; dispatch) cap=r37c_c_persona_dispatch_v1;; peer) cap=r37c_c_civ_peer_v1;; relay) cap=r37c_c_civ_relay_v1;; esac
 openssl rand -hex 24 > "$work/c-dedicated-$k-password"; chmod 600 "$work/c-dedicated-$k-password"; pw=$(cat "$work/c-dedicated-$k-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]
 printf "CREATE ROLE r37c_c_test_%s LOGIN NOINHERIT PASSWORD '%s';\nGRANT %s TO r37c_c_test_%s WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\n" "$k" "$pw" "$cap" "$k" | d_dedicated_db "$k" >/dev/null; unset pw
done
# The previous B fixture logins were removed; create new single-role isolated fixture logins only.
[[ $(b_digest) == "$b_before_restart" ]]
printf '%s\n' 'hostssl r37c_registry_fixture r37c_c_live_issuer,r37c_c_live_enroll,r37c_c_live_prepare,r37c_c_live_execute 127.0.0.1/32 scram-sha-256' >> "$work/d-business/persona/db/pg_hba.conf"
printf '%s\n' 'hostssl r37c_a_civ_fixture r37c_c_live_civ,r37c_c_live_appointment_civ 127.0.0.1/32 scram-sha-256' >> "$work/d-business/civilization/db/pg_hba.conf"
d_reload_both
for k in issuer enroll civ prepare execute appointment_civ; do
 role=$(b_role "$k"); openssl rand -hex 24 > "$work/c-live-$k-password"; chmod 600 "$work/c-live-$k-password"; pw=$(cat "$work/c-live-$k-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]
 printf "CREATE ROLE r37c_c_live_%s LOGIN NOINHERIT PASSWORD '%s';\nGRANT %s TO r37c_c_live_%s WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\n" "$k" "$pw" "$role" "$k" | d_live_db "$k" >/dev/null; unset pw
done
rr="$stage/r37c/growth-applied-delivery-package-c-recovery-reader-v1"
a_install reg "$rr/persona-recovery-reader.sql" persona.r37c_c_recovery_reader_install_approved "SELECT to_regrole('r37c_c_persona_recovery_reader_v1') IS NULL AND to_regprocedure('persona_r37c_delivery.c_recovery_receipt_v1(jsonb)') IS NULL" R37C_C_RECOVERY_INSTALL_DENIED
a_install a_civ "$rr/civilization-recovery-reader.sql" civilization.r37c_c_recovery_reader_install_approved "SELECT to_regrole('r37c_c_civ_recovery_reader_v1') IS NULL AND to_regprocedure('civilization_r37c_delivery.c_recovery_receipt_v1(jsonb)') IS NULL" R37C_C_RECOVERY_INSTALL_DENIED
echo R37C_C_RECOVERY_INSTALL_GATES_ROLLBACK=PASS
printf '%s\n' 'hostssl r37c_registry_fixture r37c_c_fixture_p_read 127.0.0.1/32 scram-sha-256' >> "$work/d-business/persona/db/pg_hba.conf"
printf '%s\n' 'hostssl r37c_a_civ_fixture r37c_c_fixture_c_read 127.0.0.1/32 scram-sha-256' >> "$work/d-business/civilization/db/pg_hba.conf"
d_reload_both
for side in persona civilization; do
 openssl rand -hex 24 > "$work/c-recovery-$side-password"; chmod 600 "$work/c-recovery-$side-password"
 pw=$(cat "$work/c-recovery-$side-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]
 if [[ $side == persona ]]; then login=r37c_c_fixture_p_read; cap=r37c_c_persona_recovery_reader_v1; else login=r37c_c_fixture_c_read; cap=r37c_c_civ_recovery_reader_v1; fi
 printf "CREATE ROLE %s LOGIN NOINHERIT PASSWORD '%s';\nGRANT %s TO %s WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\n" "$login" "$pw" "$cap" "$login" | d_side_db "$side" >/dev/null
 unset pw
done
live="$stage/r37c/growth-applied-delivery-package-d-business-routing-v1"
node "$stage/r37c/growth-applied-delivery-package-d-service-supervisor-v1/live-fixture-isolated.mjs" "$work" "$d_persona_port" "$d_civilization_port" > "$work/c-fixture.log" 2>&1 || { echo R37C_C_FIXTURE_FAILED; grep -E '^(R37C_C_[A-Z_]+=PASS|R37D_BUSINESS_REAL_[A-Z_]+=PASS|R37D_SIGNER_[A-Z_]+=PASS|R37D_SERVICE_[A-Z_0-9]+=PASS|R37C_C_FIXTURE_PHASE=|R37C_C_LIVE_SEED_PHASE=|R37C_C_LIVE_STAGE_PHASE=|R37C_C_FIXTURE_ROUTINE=|R37C_C_DURABLE_DB_SQLSTATE=|AssertionError|[Ee]rror:|[[:space:]]*actual:|[[:space:]]*expected:)' "$work/c-fixture.log" | tail -24 | cut -c1-240; exit 1; }
for m in R37C_C_CONTROL_FIXTURE=PASS R37C_C_WRITE_ROLLBACK=PASS R37C_C_CONCURRENT_CONSUME=PASS R37C_C_SIX_STAGES=PASS R37C_C_EXPIRED_APPROVAL_RECOVERY=PASS R37C_C_STOP_DENIED=PASS R37C_C_FENCED_ACTIVATION=PASS R37C_C_FENCED_UNCOMMITTED_DENIED=PASS R37C_C_FENCED_RAW_DENIED=PASS R37C_C_FENCED_GLOBAL_DUPLICATE=PASS R37C_C_FENCED_NONEXECUTION=PASS R37C_C_FENCED_STOP_BOTH=PASS R37C_C_DURABLE_CONCURRENT_ISSUE=PASS R37C_C_DURABLE_ACK_LOSS_OBSERVED=PASS R37D_BUSINESS_REAL_RELAY_COMMIT_CUT=PASS R37D_BUSINESS_REAL_PERSONA_COMMIT_CUT=PASS R37C_C_DURABLE_SIX_STAGES=PASS R37C_C_DURABLE_DUPLICATE_DENIED=PASS R37C_C_DURABLE_CLAIM_ACK_LOST_HOLD=PASS R37C_C_DURABLE_ISSUE_ACK_LOST_HOLD=PASS R37C_C_DURABLE_ADMISSION_ACK_LOST_HOLD=PASS; do grep -Fxq "$m" "$work/c-fixture.log"; echo "$m"; done
for m in R37C_C_DEDICATED_AUTH_NEGATIVE=PASS R37C_C_DEDICATED_TLS_ACL=PASS R37C_C_DEDICATED_TLS_SIX_STAGES=PASS; do grep -Fxq "$m" "$work/c-fixture.log"; echo "$m"; done
for m in R37C_C_LIVE_SECOND_BOOTSTRAP_DENIED=PASS R37C_C_LIVE_BOOTSTRAP_REUSED=PASS R37C_C_LIVE_FIXTURE_AB_ACTORS=PASS R37C_C_LIVE_AUTH_POSITIVE_PATH_NEGATIVE=PASS R37C_C_LIVE_AUTH_NORMAL_SIX_STAGES=PASS R37C_C_LIVE_AUTH_RECOVERY_SIX_STAGES=PASS R37C_C_LIVE_AUTH_HTTPS_CALLS=PASS R37C_C_LIVE_AUTH_B_HISTORY_UNCHANGED=PASS R37D_SERVICE_EIGHT_PROCESS=PASS R37D_SERVICE_LIVE_STAGES_12=PASS R37D_SERVICE_RECOVERY_READERS=PASS R37D_SERVICE_FIXTURE_CLEANUP=PASS R37C_C_LIVE_STOP_EXPIRED_REPRO=PASS R37C_C_LIVE_STOP_FRESH_PROBE_ROLLBACK=PASS R37C_C_LIVE_STOP_EXACT_FENCE_DENIED=PASS R37C_C_LIVE_STOP_NO_WRITE=PASS; do grep -Fxq "$m" "$work/c-fixture.log"; echo "$m"; done
for k in issuer enroll civ prepare execute appointment_civ; do d_live_db "$k" -c "DROP ROLE r37c_c_live_$k;" >/dev/null; rm -f -- "$work/c-live-$k-password"; done
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname LIKE 'r37c_c_live_%')") == t ]]
[[ $(a_civ -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname LIKE 'r37c_c_live_%')") == t ]]
echo R37C_C_LIVE_AUTH_LOGINS_REMOVED=PASS
grep -Fxq R37D_SIGNER_CLAIM_BOUND_TLS=PASS "$work/c-fixture.log"
[[ $(reg -At -c "SELECT (SELECT count(*) FROM persona_r37c_delivery.signer_admission_v1)=28 AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.signer_admission_v1 a JOIN persona_r37c_delivery.permit_issue_claim_v1 c USING(operation_id) WHERE a.canonical_sha256<>c.canonical_sha256 OR a.destination<>c.body->>'destination' OR a.writer_xid=c.writer_xid)") == t ]]
echo R37D_SIGNER_CLAIM_BOUND_TLS=PASS
for side in persona civilization; do reg -c "DROP ROLE r37d_c_test_sign_$side;" >/dev/null; rm -f -- "$work/d-signer-$side-password"; done
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN('r37d_c_test_sign_persona','r37d_c_test_sign_civilization'))") == t ]]
signer_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_agg(to_jsonb(x) ORDER BY operation_id)::text,'UTF8')),'hex') FROM persona_r37c_delivery.signer_admission_v1 x"; }
signer_before=$(signer_digest); [[ $signer_before =~ ^[0-9a-f]{64}$ ]]
b_before_restart=$(b_digest); [[ $b_before_restart =~ ^[0-9a-f]{64}$ ]]
for k in issuer dispatch peer relay; do d_dedicated_db "$k" -c "DROP ROLE r37c_c_test_$k;" >/dev/null; rm -f -- "$work/c-dedicated-$k-password"; done
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN('r37c_c_test_issuer','r37c_c_test_dispatch','r37c_c_test_peer','r37c_c_test_relay'))") == t ]]
[[ $(a_civ -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN('r37c_c_test_issuer','r37c_c_test_dispatch','r37c_c_test_peer','r37c_c_test_relay'))") == t ]]
echo R37C_C_DEDICATED_LOGINS_REMOVED=PASS
reg -c 'REVOKE r37c_a_control_writer_v1 FROM r37c_c_fixture_control; DROP ROLE r37c_c_fixture_control;' >/dev/null; rm -f -- "$work/c-control-password"
[[ $(reg -At -c "SELECT to_regrole('r37c_c_fixture_control') IS NULL") == t ]]
echo R37C_C_FIXTURE_LOGIN_REMOVED=PASS
c_p_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM persona_r37c_delivery.operation_receipt_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM persona_r37c_delivery.consumption_intent_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM persona_r37c_delivery.intent_attestation_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM persona_r37c_delivery.completion_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM persona_r37c_delivery.completion_attestation_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY approval_id) FROM persona_applied_delivery_admin.applied_delivery_approval_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY review_id) FROM persona_applied_delivery_admin.applied_delivery_review_v1 x))::text,'UTF8')),'hex');"; }
c_c_digest(){ a_civ -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM civilization_r37c_delivery.operation_receipt_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM civilization_r37c_delivery.source_receipt_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY intent_id) FROM civilization_r37c_delivery.source_attestation_v1 x))::text,'UTF8')),'hex');"; }
[[ $(reg -At -c "SELECT (SELECT count(*) FROM persona_r37c_delivery.operation_receipt_v1)=16 AND (SELECT count(*) FROM persona_r37c_delivery.consumption_intent_v1)=4 AND (SELECT count(*) FROM persona_r37c_delivery.completion_attestation_v1)=4 AND (SELECT count(*) FROM persona_applied_delivery_admin.applied_delivery_approval_v1)=6") == t ]]
[[ $(a_civ -At -c "SELECT (SELECT count(*) FROM civilization_r37c_delivery.operation_receipt_v1)=8 AND (SELECT count(*) FROM civilization_r37c_delivery.source_attestation_v1)=4") == t ]]
[[ $(reg -At -c "SELECT (SELECT count(*) FROM persona_r37c_delivery.global_reservation_v1)=29 AND (SELECT count(*) FROM persona_r37c_delivery.global_authority_claim_v1)=39 AND (SELECT count(*) FROM persona_r37c_delivery.destination_attempt_v1 WHERE state='executed')=16 AND (SELECT count(*) FROM persona_r37c_delivery.destination_attempt_v1 WHERE state='nonexecution')=1 AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.operation_receipt_v1 r LEFT JOIN persona_r37c_delivery.destination_attempt_v1 a USING(operation_id) WHERE a.operation_id IS NULL OR a.state<>'executed' OR a.writer_xid<>r.writer_xid)") == t ]]
[[ $(a_civ -At -c "SELECT (SELECT count(*) FROM civilization_r37c_delivery.destination_attempt_v1 WHERE state='executed')=8 AND NOT EXISTS(SELECT 1 FROM civilization_r37c_delivery.operation_receipt_v1 r LEFT JOIN civilization_r37c_delivery.destination_attempt_v1 a USING(operation_id) WHERE a.operation_id IS NULL OR a.state<>'executed' OR a.writer_xid<>r.writer_xid)") == t ]]
echo R37C_C_FENCED_RECEIPT_LINKS=PASS
[[ $(reg -At -c "SELECT (SELECT count(*) FROM persona_r37c_delivery.permit_issue_claim_v1)=29 AND (SELECT count(*) FROM persona_r37c_delivery.permit_issue_record_v1)=28 AND (SELECT count(*) FROM persona_r37c_delivery.permit_dispatch_claim_v1)=25 AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.permit_issue_claim_v1 c JOIN persona_r37c_delivery.permit_issue_record_v1 i USING(operation_id) WHERE c.writer_xid=i.writer_xid OR c.body IS DISTINCT FROM i.proof->'body') AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.permit_dispatch_claim_v1 d JOIN persona_r37c_delivery.permit_issue_record_v1 i USING(operation_id) WHERE d.writer_xid=i.writer_xid OR d.signed_sha256<>i.signed_sha256)") == t ]]
lost=$(sed -n 's/^R37C_C_DURABLE_ADMISSION_LOST_ID=//p' "$work/c-fixture.log"); [[ $lost =~ ^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$ ]]
[[ $(reg -At -c "SELECT EXISTS(SELECT 1 FROM persona_r37c_delivery.permit_dispatch_claim_v1 WHERE operation_id='$lost'::uuid) AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.destination_attempt_v1 WHERE operation_id='$lost'::uuid)") == t ]]
[[ $(a_civ -At -c "SELECT NOT EXISTS(SELECT 1 FROM civilization_r37c_delivery.destination_attempt_v1 WHERE operation_id='$lost'::uuid)") == t ]]
for side in persona civilization; do
 reg -At -c "SELECT d.operation_id::text||'|'||d.signed_sha256 FROM persona_r37c_delivery.permit_dispatch_claim_v1 d JOIN persona_r37c_delivery.permit_issue_record_v1 i USING(operation_id) WHERE i.proof->'body'->>'destination'='$side' AND d.operation_id<>'$lost'::uuid ORDER BY d.operation_id" > "$work/durable-$side-ledger"
 db=reg; [[ $side == persona ]] || db=a_civ
 "$db" -At -c "SELECT operation_id::text||'|'||permit_sha256 FROM ${side}_r37c_delivery.destination_attempt_v1 WHERE state='executed' ORDER BY operation_id" > "$work/durable-$side-receipts"
 cmp -s "$work/durable-$side-ledger" "$work/durable-$side-receipts"
done
echo R37C_C_DURABLE_LEDGER_LINKS=PASS
issue_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM persona_r37c_delivery.permit_issue_claim_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM persona_r37c_delivery.permit_issue_record_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM persona_r37c_delivery.permit_dispatch_claim_v1 x))::text,'UTF8')),'hex');"; }
issue_before=$(issue_digest); [[ $issue_before =~ ^[0-9a-f]{64}$ ]]
fence_digest(){ local db=$1 side=$2; "$db" -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM ${side}_r37c_delivery.destination_attempt_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY revision) FROM ${side}_r37c_delivery.destination_fence_event_v1 x))::text,'UTF8')),'hex');"; }
reservation_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(x) ORDER BY operation_id) FROM persona_r37c_delivery.global_reservation_v1 x),(SELECT jsonb_agg(to_jsonb(x) ORDER BY claim_id) FROM persona_r37c_delivery.global_authority_claim_v1 x))::text,'UTF8')),'hex');"; }
fpa=$(fence_digest reg persona); fca=$(fence_digest a_civ civilization); fra=$(reservation_digest); [[ $fpa =~ ^[0-9a-f]{64}$ && $fca =~ ^[0-9a-f]{64}$ && $fra =~ ^[0-9a-f]{64}$ ]]
pd=$(c_p_digest); cdig=$(c_c_digest); [[ $pd =~ ^[0-9a-f]{64}$ && $cdig =~ ^[0-9a-f]{64}$ ]]
d_restart_independent
[[ $(c_p_digest) == "$pd" && $(c_c_digest) == "$cdig" && $(c_sealed_digest) == "$c_prior" && $(b_digest) == "$b_before_restart" ]]
echo R37C_C_RESTART_EXACT=PASS
[[ $(fence_digest reg persona) == "$fpa" && $(fence_digest a_civ civilization) == "$fca" && $(reservation_digest) == "$fra" ]]
echo R37C_C_FENCED_RESTART_EXACT=PASS
[[ $(issue_digest) == "$issue_before" ]]
echo R37C_C_DURABLE_RESTART_EXACT=PASS
[[ $(signer_digest) == "$signer_before" ]]
echo R37D_SIGNER_RESTART_EXACT=PASS
