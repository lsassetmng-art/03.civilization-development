# Runs only inside the previously verified disposable R36/R37B PG17 cluster.
phase=r37b_private_ports
[[ $(r37b_digest) == "$r37b_before" && $(r37b_guard_state) == "$r37b_guard_after" ]]
[[ $(psql_local -d postgres -At -c "SELECT current_setting('data_directory')||'|'||current_setting('listen_addresses')||'|'||current_setting('server_version_num')") == "$work/db|127.0.0.1|170011" ]]
pp="$stage/r37ports"
# Snapshot existing functions, table ACLs, RLS, constraints, policies and triggers. Only the exact new function names are omitted.
r37p_legacy(){
 psql_local -d "$1" -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(jsonb_build_array(p.oid,pg_get_functiondef(p.oid),p.proowner,p.proacl) ORDER BY p.oid) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN ('persona_admin','persona_applied_delivery_admin','civilization_auth','integration') AND p.prokind='f' AND p.proname NOT IN ('private_sealed_authority_v1','sealed_subject_check_v1','private_sealed_review_subject_v1','private_sealed_approval_subject_v1','private_sealed_reviewer_subject_v1','assert_sealed_storage_v1','sealed_review_row_v1','check_sealed_write_v1','private_load_sealed_review_v1','private_check_sealed_review_v1','private_check_sealed_approval_v1','private_record_sealed_review_v1','private_record_sealed_approval_v1','private_recheck_sealed_review_v1','private_recheck_sealed_approval_v1')),(SELECT jsonb_agg(jsonb_build_array(c.oid,c.relowner,c.relacl,c.relrowsecurity,c.relforcerowsecurity) ORDER BY c.oid) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('persona_admin','persona_applied_delivery_admin','civilization_auth','integration')),(SELECT jsonb_agg(jsonb_build_array(c.oid,pg_get_constraintdef(c.oid)) ORDER BY c.oid) FROM pg_constraint c JOIN pg_namespace n ON n.oid=c.connamespace WHERE n.nspname IN ('persona_admin','persona_applied_delivery_admin','civilization_auth','integration')),(SELECT jsonb_agg(jsonb_build_array(t.oid,pg_get_triggerdef(t.oid),t.tgenabled) ORDER BY t.oid) FROM pg_trigger t JOIN pg_class c ON c.oid=t.tgrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('persona_admin','persona_applied_delivery_admin','civilization_auth','integration')),(SELECT jsonb_agg(jsonb_build_array(p.oid,p.polname,p.polcmd,p.polroles,p.polqual::text,p.polwithcheck::text) ORDER BY p.oid) FROM pg_policy p JOIN pg_class c ON c.oid=p.polrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('persona_admin','persona_applied_delivery_admin','civilization_auth','integration')))::text,'UTF8')),'hex');"
}
r37p_persona_before=$(r37p_legacy persona_fixture); r37p_civ_before=$(r37p_legacy postgres)
[[ $r37p_persona_before =~ ^[a-f0-9]{64}$ && $r37p_civ_before =~ ^[a-f0-9]{64}$ ]]
r37p_unchanged(){ [[ $(r37p_legacy persona_fixture) == "$r37p_persona_before" && $(r37p_legacy postgres) == "$r37p_civ_before" && $(r37b_digest) == "$r37b_before" && $(r37b_guard_state) == "$r37b_guard_after" && $(psql_local -d persona_fixture -At -f "$work/evidence.sql") == "$before" ]]; }
psql_local -d postgres <<'R37P_ROLES'
CREATE ROLE r37b_sealed_review_writer_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE r37b_sealed_approval_writer_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE r37b_civ_sealed_review_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE r37b_civ_sealed_approval_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
R37P_ROLES
r37p_install(){
 local db=$1 owner=$2 gate=$3 file=$4 denied=$5 sig=$6
 [[ $(psql_local -d "$db" -At -c "SELECT to_regprocedure('$sig') IS NULL") == t ]]
 if psql_local -d "$db" -c "SET ROLE $owner" -f "$pp/$file" > "$work/r37p-denied.log" 2>&1; then echo R37P_INSTALL_GATE_BYPASS; return 1; fi
 grep -q "$denied" "$work/r37p-denied.log" || { cat "$work/r37p-denied.log"; return 1; }
 [[ $(psql_local -d "$db" -At -c "SELECT to_regprocedure('$sig') IS NULL") == t ]]
 sed '$s/^COMMIT;$/ROLLBACK;/' "$pp/$file" > "$work/r37p-rollback.sql"
 [[ $(tail -n1 "$work/r37p-rollback.sql") == 'ROLLBACK;' ]]
 psql_local -d "$db" -c "SET ROLE $owner" -c "SET $gate='yes'" -f "$work/r37p-rollback.sql"
 [[ $(psql_local -d "$db" -At -c "SELECT to_regprocedure('$sig') IS NULL") == t ]]
 r37p_unchanged
 psql_local -d "$db" -c "SET ROLE $owner" -c "SET $gate='yes'" -f "$pp/$file"
 [[ $(psql_local -d "$db" -At -c "SELECT to_regprocedure('$sig') IS NOT NULL") == t ]]
 r37p_unchanged
 echo "PASS|R37P_INSTALL_ROLLBACK:$file"
}
r37p_install persona_fixture persona_admin_storage_owner_v1 persona_admin.sealed_authority_install_approved persona-sealed-authority.sql R37B_PERSONA_INSTALL_DENIED 'persona_admin.private_sealed_authority_v1(jsonb,jsonb,jsonb)'
r37p_install postgres civilization_auth_owner civilization.sealed_authority_install_approved civ-sealed-authority.sql R37B_CIV_INSTALL_DENIED 'civilization_auth.private_sealed_review_subject_v1(text,jsonb)'
# Read-only catalogue diagnostics before writer install. Hash mismatch never authorizes installation.
psql_local -d persona_fixture -At -c "SELECT 'R37P_CATALOG_BODY_MD5='||n.nspname||'.'||p.proname||'|'||md5(p.prosrc)||'|'||p.proowner::regrole::text||'|'||p.prosecdef::text FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE (n.nspname='persona_applied_delivery_admin' AND p.proname IN ('decode_signed_body_v1','sealed_observation_link_digest_v2','prepare_review_row_v2','prepare_approval_row_v2')) OR (n.nspname='persona_admin' AND p.proname='private_sealed_authority_v1') ORDER BY n.nspname,p.proname;"
r37p_install persona_fixture persona_applied_delivery_storage_owner_v1 persona_admin.sealed_write_install_approved sealed-write.sql R37B_WRITE_INSTALL_DENIED 'persona_applied_delivery_admin.private_check_sealed_review_v1(bytea,jsonb)'
echo R37P_INSTALL_ROLLBACK_PASS=3
# Only disposable fixture credentials and loopback TLS. No grants on any production DB.
r37p_password=$(cat "$work/fixture-password"); [[ $r37p_password =~ ^[a-f0-9]{48}$ ]]
{
 for pair in 'r37p_fixture_review:r37b_sealed_review_writer_v1' 'r37p_fixture_approval:r37b_sealed_approval_writer_v1' 'r37p_fixture_civ_review:r37b_civ_sealed_review_v1' 'r37p_fixture_civ_approval:r37b_civ_sealed_approval_v1'; do
  login=${pair%:*}; role=${pair#*:}; printf "CREATE ROLE %s LOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD '%s';\nGRANT %s TO %s WITH INHERIT FALSE, SET TRUE;\n" "$login" "$r37p_password" "$role" "$login"
 done
} | psql_local -d postgres
unset r37p_password
cat >> "$work/db/pg_hba.conf" <<'R37P_HBA'
hostssl persona_fixture r37p_fixture_review,r37p_fixture_approval 127.0.0.1/32 scram-sha-256
hostssl postgres r37p_fixture_civ_review,r37p_fixture_civ_approval 127.0.0.1/32 scram-sha-256
R37P_HBA
pg_ctl -D "$work/db" reload
node "$pp/private-ports-fixture.test.mjs" "$work" "$port" | tee "$work/r37p-results.txt"
grep -Fxq R37P_PRIVATE_TLS_PASS=12 "$work/r37p-results.txt"
r37p_unchanged
# New catalog objects, ACLs and grants remain exactly identical after restart.
r37p_catalog(){ psql_local -d "$1" -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(jsonb_build_array(p.oid,pg_get_functiondef(p.oid),p.proowner,p.proacl) ORDER BY p.oid) FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN ('persona_admin','persona_applied_delivery_admin','civilization_auth') AND p.prokind='f'),(SELECT jsonb_agg(jsonb_build_array(oid,nspowner,nspacl) ORDER BY oid) FROM pg_namespace WHERE nspname IN ('persona_admin','persona_applied_delivery_admin','civilization_auth')),(SELECT jsonb_agg(jsonb_build_array(roleid,member,grantor,admin_option,inherit_option,set_option) ORDER BY roleid,member,grantor) FROM pg_auth_members))::text,'UTF8')),'hex');"; }
r37p_p_after=$(r37p_catalog persona_fixture); r37p_c_after=$(r37p_catalog postgres)
[[ $r37p_p_after =~ ^[a-f0-9]{64}$ && $r37p_c_after =~ ^[a-f0-9]{64}$ ]]
pg_ctl -D "$work/db" -m fast -w stop
pg_ctl -D "$work/db" -l "$work/server.log" -w start
r37p_unchanged
[[ $(r37p_catalog persona_fixture) == "$r37p_p_after" && $(r37p_catalog postgres) == "$r37p_c_after" ]]
echo R37P_RESTART_EXACT=PASS
echo R37P_OLD_EVIDENCE_ACL=PASS
echo R37P_REAL_AUTH=NOT_RUN
echo R37P_AUTHORIZED_WRITE=NOT_RUN
echo R37P_SCOPE=ISOLATED_SQL_TLS_ACL_ONLY
