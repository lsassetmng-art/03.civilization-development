# Sourced only by the pinned, already isolated R3 PG17 rehearsal. No production endpoints.
phase=r37c_package_a
adir="$stage/r37c/growth-applied-delivery-package-a-v2"
[[ -d $work/db && ! -L $work/db && -f $work/db/postmaster.pid ]]
[[ $(reg -At -c "SELECT current_database()||'|'||current_setting('data_directory')||'|'||current_setting('server_version_num')||'|'||current_setting('listen_addresses')||'|'||(inet_server_addr() IS NULL)::text") == "r37c_registry_fixture|$work/db|170011|127.0.0.1|true" ]]
# Reuse exact Auth chain already pinned by the original R36 runner. No production rows.
reg -c 'CREATE ROLE d1_persona_fixture_owner NOLOGIN NOINHERIT; CREATE ROLE d1_persona_bridge_executor_v1 NOLOGIN NOINHERIT; GRANT CREATE ON DATABASE r37c_registry_fixture TO d1_persona_fixture_owner;' >/dev/null
reg <<'A_AUTH_FIXTURE'
SET ROLE d1_persona_fixture_owner;
CREATE SCHEMA auth AUTHORIZATION d1_persona_fixture_owner;
CREATE SCHEMA integration AUTHORIZATION d1_persona_fixture_owner;
REVOKE ALL ON SCHEMA auth,integration FROM PUBLIC;
CREATE TYPE auth.aal_level AS ENUM ('aal1','aal2','aal3');
CREATE TABLE auth.users(id uuid PRIMARY KEY,banned_until timestamptz,deleted_at timestamptz,is_anonymous boolean NOT NULL DEFAULT false);
CREATE TABLE auth.sessions(id uuid PRIMARY KEY,user_id uuid NOT NULL REFERENCES auth.users(id),aal auth.aal_level,not_after timestamptz);
REVOKE ALL ON ALL TABLES IN SCHEMA auth FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
A_AUTH_FIXTURE
# Source files were pinned and exact-extracted by R36. The original verifier is staged as an exact dependency.
reg -c 'SET ROLE d1_persona_fixture_owner' -f "$work/exact-205.sql" -c "SET integration.d1_bridge_approved='yes'" -f "$d1/persona-bridge.sql" -c 'RESET ROLE' -c 'REVOKE CREATE ON DATABASE r37c_registry_fixture FROM d1_persona_fixture_owner' >/dev/null
reg_psql -d postgres -c 'CREATE DATABASE r37c_a_civ_fixture'
a_civ(){ reg_psql -d r37c_a_civ_fixture "$@"; }
a_civ -c 'CREATE ROLE civilization_auth_owner NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_runtime NOLOGIN; GRANT CREATE ON DATABASE r37c_a_civ_fixture TO civilization_auth_owner;' >/dev/null
while read -r name gate; do
 a_civ -c "SET ROLE civilization_auth_owner; SET civilization.$gate='yes';" -f "$work/auth-source/$name" >/dev/null
 if [[ $name == r22_r102_civilization_auth_foundation.sql ]]; then a_civ -c 'REVOKE CREATE ON DATABASE r37c_a_civ_fixture FROM civilization_auth_owner' >/dev/null; fi
done <<'A_CIV_CHAIN'
r22_r102_civilization_auth_foundation.sql auth_schema_approved
r22_r103_civilization_auth_runtime.sql auth_runtime_approved
r22_r104_auth_security.sql auth_security_approved
r22_r115_os_handoff.sql auth_handoff_approved
r22_r119_os_handoff_session.sql auth_handoff_session_approved
r22_r124_c2b1_handoff_revision.sql auth_handoff_revision_approved
r22_r124_session_rotation.sql auth_session_rotation_approved
A_CIV_CHAIN
a_civ -c 'SET ROLE civilization_auth_owner' -c "SET civilization.auth_persona_binding_approved='yes'" -f "$d1/identity-binding.sql" -c 'RESET ROLE' >/dev/null
echo R37C_A_EXACT_AUTH_CHAIN=PASS
# All three migrations: unapproved denial, transactional installation rollback, approved install.
a_install(){
 local which=$1 file=$2 guc=$3 absent=$4 deny=$5
 if "$which" -f "$file" > "$work/a-denied.log" 2>&1; then echo R37C_A_INSTALL_BYPASS; return 1; fi
 grep -Fq "$deny" "$work/a-denied.log"
 [[ $("$which" -At -c "$absent") == t ]]
 [[ $(grep -c '^COMMIT;$' "$file") == 1 && $(tail -1 "$file") == COMMIT\; ]]
 sed '$s/^COMMIT;$/ROLLBACK;/' "$file" > "$work/a-rollback.sql"
 "$which" -c "SET $guc='yes'" -f "$work/a-rollback.sql" > "$work/a-install.log" 2>&1 || { echo R37C_A_ROLLBACK_INSTALL_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/a-install.log" | tail -6 | cut -c1-240; return 1; }
 [[ $("$which" -At -c "$absent") == t ]]
 "$which" -c "SET $guc='yes'" -f "$file" > "$work/a-install.log" 2>&1 || { echo R37C_A_INSTALL_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/a-install.log" | tail -6 | cut -c1-240; return 1; }
}
a_install reg "$adir/persona-control.sql" personaos.r37c_a_install_approved "SELECT to_regnamespace('persona_r37c_control') IS NULL AND to_regrole('r37c_a_control_writer_v1') IS NULL AND to_regrole('r37c_a_management_issuer_v1') IS NULL" R37C_A_INSTALL_DENIED
a_install reg "$adir/persona-auth.sql" personaos.r37c_a_install_approved "SELECT to_regprocedure('persona_r37c_keys.a_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text,jsonb)') IS NULL AND has_function_privilege('r37c_enroll_cap_v1','persona_r37c_keys.cap_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text)','EXECUTE')" R37C_A_AUTH_INSTALL_DENIED
a_install a_civ "$adir/civ-auth.sql" civilization.r37c_a_install_approved "SELECT to_regrole('r37c_a_civ_reader_v1') IS NULL AND to_regprocedure('civilization_auth.a_actor_v1(text,jsonb)') IS NULL" R37C_A_CIV_INSTALL_DENIED
echo R37C_A_INSTALL_GATES_ROLLBACK=PASS
# Only disposable TLS users. No owner or multiple membership.
cat >> "$work/db/pg_hba.conf" <<'A_HBA'
hostssl r37c_registry_fixture r37c_a_fixture_control,r37c_a_fixture_issuer,r37c_a_fixture_enroll,r37c_a_fixture_revoke 127.0.0.1/32 scram-sha-256
hostssl r37c_a_civ_fixture r37c_a_fixture_civ 127.0.0.1/32 scram-sha-256
A_HBA
pg_ctl -D "$work/db" reload >/dev/null
for k in control issuer enroll revoke civ; do
 case "$k" in control) role=r37c_a_control_writer_v1;; issuer) role=r37c_a_management_issuer_v1;; enroll|revoke) role=r37c_${k}_cap_v1;; civ) role=r37c_a_civ_reader_v1;; esac
 openssl rand -hex 24 > "$work/a-$k-password"; chmod 600 "$work/a-$k-password"
 a_pw=$(cat "$work/a-$k-password"); [[ $a_pw =~ ^[0-9a-f]{48}$ ]]
 printf "CREATE ROLE r37c_a_fixture_%s LOGIN NOINHERIT PASSWORD '%s';\nGRANT %s TO r37c_a_fixture_%s WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\n" "$k" "$a_pw" "$role" "$k" | reg >/dev/null
 unset a_pw
done
node "$adir/a-fixture.mjs" "$work" "$port" > "$work/a-fixture.log" 2>&1 || { echo R37C_A_FIXTURE_FAILED; grep -E '^(R37C_A_[A-Z_]+=PASS|R37C_A_DB_SQLSTATE=|R37C_A_FAILURE_PHASE=|R37C_A_RESULT=|AssertionError|[Ee]rror:|code:|[[:space:]]*actual:|[[:space:]]*expected:)' "$work/a-fixture.log" | tail -18 | cut -c1-240; exit 1; }
for m in R37C_A_CONTROL_CAS=PASS R37C_A_MANAGEMENT_ISSUER=PASS R37C_A_HANDOFF_SEED_RLS_REPRO=PASS R37C_A_CANONICAL_HANDOFF_SEED=PASS R37C_A_REVOKE_DISABLED_TARGET=PASS R37C_A_AUTH_CIV_ALL_ROLES=PASS R37C_A_BAD_TOKEN_MFA=PASS R37C_A_CIV_REVOKED_BINDING=PASS R37C_A_RUNTIME_ACL=PASS R37C_A_WRITE_FIRST_STOP=PASS R37C_A_STOP_FIRST=PASS; do grep -Fxq "$m" "$work/a-fixture.log"; echo "$m"; done
for k in control issuer enroll revoke civ; do
 case "$k" in control) role=r37c_a_control_writer_v1;; issuer) role=r37c_a_management_issuer_v1;; enroll|revoke) role=r37c_${k}_cap_v1;; civ) role=r37c_a_civ_reader_v1;; esac
 reg -c "REVOKE $role FROM r37c_a_fixture_$k; DROP ROLE r37c_a_fixture_$k;" >/dev/null
 rm -f -- "$work/a-$k-password"
done
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname LIKE 'r37c_a_fixture_%')") == t ]]
echo R37C_A_FIXTURE_LOGINS_REMOVED=PASS
a_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(p) ORDER BY deployment,revision) FROM persona_r37c_control.pin_event p),(SELECT jsonb_agg(to_jsonb(i) ORDER BY approval_id) FROM persona_r37c_control.management_intent i),(SELECT jsonb_agg(to_jsonb(e) ORDER BY approval_id) FROM persona_r37c_management.management_evidence e),(SELECT jsonb_agg(to_jsonb(a) ORDER BY authorization_id) FROM persona_r37c_keys.authorization_consumption a))::text,'UTF8')),'hex')"; }
a_before=$(a_digest); [[ $a_before =~ ^[0-9a-f]{64}$ ]]
pg_ctl -D "$work/db" -m fast -w stop
pg_ctl -D "$work/db" -l "$work/registry-server.log" -w start
[[ $(a_digest) == "$a_before" ]]
[[ $(reg -At -c "SELECT EXISTS(SELECT 1 FROM persona_r37c_control.pin_event WHERE NOT enabled) AND NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname LIKE 'r37c_a_fixture_%')") == t ]]
echo R37C_A_RESTART_EXACT=PASS
