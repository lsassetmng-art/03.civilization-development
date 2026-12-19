# Sourced only after R36's isolated real TLS and restart tests succeeded.
phase=r37b_storage_migration
[[ $(r36_review_digest) == "$r36_before" ]]
r37b_schema(){ psql_local -d persona_fixture -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(jsonb_build_array(p.oid,p.prosrc,p.proowner,p.proacl,p.proconfig,p.prosecdef) ORDER BY p.oid) FROM pg_proc p WHERE p.pronamespace='persona_applied_delivery_admin'::regnamespace AND p.proname NOT IN ('prepare_review_row_v2','prepare_approval_row_v2','sealed_observation_link_digest_v2')),(SELECT jsonb_agg(jsonb_build_array(c.oid,c.relacl,c.relowner,c.relrowsecurity,c.relforcerowsecurity) ORDER BY c.oid) FROM pg_class c WHERE c.relnamespace='persona_applied_delivery_admin'::regnamespace),(SELECT jsonb_agg(jsonb_build_array(c.oid,pg_get_constraintdef(c.oid)) ORDER BY c.oid) FROM pg_constraint c WHERE c.connamespace='persona_applied_delivery_admin'::regnamespace),(SELECT jsonb_agg(jsonb_build_array(p.oid,p.polname,p.polroles,p.polcmd,p.polqual::text,p.polwithcheck::text) ORDER BY p.oid) FROM pg_policy p WHERE p.polrelid IN ('persona_applied_delivery_admin.applied_delivery_review_v1'::regclass,'persona_applied_delivery_admin.applied_delivery_approval_v1'::regclass)),(SELECT jsonb_agg(jsonb_build_array(t.oid,pg_get_triggerdef(t.oid)) ORDER BY t.oid) FROM pg_trigger t WHERE t.tgrelid IN ('persona_applied_delivery_admin.applied_delivery_review_v1'::regclass,'persona_applied_delivery_admin.applied_delivery_approval_v1'::regclass) AND t.tgname<>'prepare_insert'))::text,'UTF8')),'hex');"; }
r37b_guard_state(){ psql_local -d persona_fixture -At -c "SELECT count(*) FROM pg_proc WHERE pronamespace='persona_applied_delivery_admin'::regnamespace AND proname IN ('prepare_review_row_v2','prepare_approval_row_v2','sealed_observation_link_digest_v2'); SELECT string_agg(t.tgfoid::regprocedure::text,',' ORDER BY t.tgrelid) FROM pg_trigger t WHERE t.tgrelid IN ('persona_applied_delivery_admin.applied_delivery_review_v1'::regclass,'persona_applied_delivery_admin.applied_delivery_approval_v1'::regclass) AND t.tgname='prepare_insert';"; }
r37b_schema_before=$(r37b_schema); [[ $r37b_schema_before =~ ^[0-9a-f]{64}$ ]]
r37b_guard_before=$(r37b_guard_state)
if psql_local -d persona_fixture -c 'SET ROLE persona_applied_delivery_storage_owner_v1' -f "$stage/r37b/sealed-storage-migration.sql" > "$work/r37b-install-denied.log" 2>&1; then echo R37B_UNAPPROVED_INSTALL_BYPASS; exit 1; fi
grep -q R37B_INSTALL_DENIED "$work/r37b-install-denied.log"
[[ $(r37b_guard_state) == "$r37b_guard_before" && $(r36_review_digest) == "$r36_before" && $(r37b_schema) == "$r37b_schema_before" ]]
echo R37B_UNAPPROVED_INSTALL_DENIED=PASS
# Test transactional DDL rollback using the exact migration with only its final COMMIT replaced by ROLLBACK.
sed '$s/^COMMIT;$/ROLLBACK;/' "$stage/r37b/sealed-storage-migration.sql" > "$work/r37b-rollback.sql"
[[ $(tail -n1 "$work/r37b-rollback.sql") == 'ROLLBACK;' ]]
psql_local -d persona_fixture -c 'SET ROLE persona_applied_delivery_storage_owner_v1' -c "SET persona_admin.applied_delivery_sealed_storage_install_approved='yes'" -f "$work/r37b-rollback.sql"
[[ $(r37b_guard_state) == "$r37b_guard_before" && $(r36_review_digest) == "$r36_before" && $(r37b_schema) == "$r37b_schema_before" ]]
echo R37B_MIGRATION_ROLLBACK=PASS
psql_local -d persona_fixture -c 'SET ROLE persona_applied_delivery_storage_owner_v1' -c "SET persona_admin.applied_delivery_sealed_storage_install_approved='yes'" -f "$stage/r37b/sealed-storage-migration.sql"
[[ $(r37b_schema) == "$r37b_schema_before" && $(r36_review_digest) == "$r36_before" ]]
[[ $(r37b_guard_state | head -1) == 3 ]]
echo R37B_MIGRATION_OLD_ROWS_ACL=PASS
node "$stage/r37b/storage-fixture.test.mjs" "$work" "$port" | tee "$work/r37b-results.txt"
grep -Fxq R37B_STORAGE_FIXTURE_PASS=11 "$work/r37b-results.txt"
r37b_digest(){ psql_local -d persona_fixture -At -c "SET timezone='UTC'; SELECT CASE WHEN (SELECT count(*) FROM persona_applied_delivery_admin.applied_delivery_review_v1)=3 AND (SELECT count(*) FROM persona_applied_delivery_admin.applied_delivery_approval_v1)=1 THEN encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(t) ORDER BY review_id) FROM persona_applied_delivery_admin.applied_delivery_review_v1 t),(SELECT jsonb_agg(to_jsonb(t) ORDER BY approval_id) FROM persona_applied_delivery_admin.applied_delivery_approval_v1 t))::text,'UTF8')),'hex') ELSE 'INVALID' END;"; }
r37b_before=$(r37b_digest); [[ $r37b_before =~ ^[0-9a-f]{64}$ ]]; r37b_guard_after=$(r37b_guard_state)
pg_ctl -D "$work/db" -m fast -w stop
pg_ctl -D "$work/db" -l "$work/server.log" -w start
[[ $(r37b_digest) == "$r37b_before" && $(r37b_guard_state) == "$r37b_guard_after" && $(r37b_schema) == "$r37b_schema_before" && $(psql_local -d persona_fixture -At -f "$work/evidence.sql") == "$before" && $(legacy_functions persona_fixture persona_admin) == "$oldp" && $(legacy_functions postgres civilization_auth) == "$oldc" ]]
echo R37B_RESTART_EXACT_STORAGE=PASS
