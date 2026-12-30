#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
export LC_ALL=C
cd "$1"
pgbin="$PWD/pgbin"
for c in postgres initdb pg_ctl psql; do [[ -x "$pgbin/$c" ]] && "$pgbin/$c" --version | grep -Eq '17\.11([[:space:]]|$)' || { echo "HOLD=PG17_$c"; exit 2; }; done
[[ $(df -Pk . | awk 'END{print $4}') -ge 262144 ]] || { echo HOLD=DISK; exit 2; }
[[ $(awk '/MemAvailable:/{print $2}' /proc/meminfo) -ge 131072 ]] || { echo HOLD=MEMORY; exit 2; }
mkdir -m 700 socket
sock="$PWD/socket"; port=54321; started=0; phase=init
cleanup(){ rc=$?; trap - EXIT; set +e; if ((started)); then if "$pgbin/pg_ctl" -D "$PWD/db" -m fast -w -t 30 stop >stop.log 2>&1; then echo ISOLATED_CLUSTER_STOP=PASS; else echo HOLD=ISOLATED_CLUSTER_STOP_FAILED; rc=99; fi; fi; if ((rc)); then printf 'HOLD=OAUTH_PG17_PHASE_%s_RC_%s\n' "$phase" "$rc"; for f in init.log start.log setup.log phase-one.log race.log phase-two.log restart.log; do [[ ! -f $f ]] || grep -E 'ERROR:|FATAL:|DETAIL:|CONTEXT:|PANIC:' "$f" | tail -5 | cut -c1-220; done; fi; exit "$rc"; }
trap cleanup EXIT; trap 'echo "REMOTE_TEST_ERROR_LINE=$LINENO"' ERR; trap 'exit 130' INT; trap 'exit 143' TERM HUP
"$pgbin/initdb" -D db -U civilization --encoding=UTF8 --locale=C --auth-local=trust --auth-host=scram-sha-256 >init.log 2>&1
cat >> db/postgresql.conf <<CONF
listen_addresses=''
port=$port
unix_socket_directories='$sock'
unix_socket_permissions=0700
shared_buffers='16MB'
max_connections=12
log_statement='none'
CONF
printf 'local all civilization trust\n' > db/pg_hba.conf
"$pgbin/pg_ctl" -D "$PWD/db" -l "$PWD/postgres.log" -w start >start.log 2>&1; started=1
psql(){ "$pgbin/psql" -X -qAt -v ON_ERROR_STOP=1 -h "$sock" -p "$port" -U civilization "$@"; }
phase=baseline
psql -d postgres -c 'CREATE ROLE civilization_auth_owner NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_runtime NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_oauth_issuer_v1 NOLOGIN NOINHERIT;' >setup.log 2>&1
psql -d postgres -c 'CREATE DATABASE r37e_oauth OWNER civilization_auth_owner' >>setup.log 2>&1
while read -r f gate; do
 psql -d r37e_oauth -c "SET ROLE civilization_auth_owner; SET civilization.$gate='yes'" -f "baseline/$f" >>setup.log 2>&1
 done <<'BASELINE'
r22_r102_civilization_auth_foundation.sql auth_schema_approved
r22_r103_civilization_auth_runtime.sql auth_runtime_approved
r22_r104_auth_security.sql auth_security_approved
r22_r115_os_handoff.sql auth_handoff_approved
r22_r119_os_handoff_session.sql auth_handoff_session_approved
r22_r124_c2b1_handoff_revision.sql auth_handoff_revision_approved
r22_r124_session_rotation.sql auth_session_rotation_approved
identity-binding.sql auth_persona_binding_approved
BASELINE
printf 'BASELINE_SQL_8=PASS\n'
phase=install_gate
if psql -d r37e_oauth -c 'SET ROLE civilization_auth_owner' -f oauth-session.sql >expected-deny.log 2>&1; then echo HOLD=UNAPPROVED_INSTALL_ACCEPTED; exit 2; fi
grep -q 'OAUTH_INSTALL_DENIED' expected-deny.log
psql -d postgres -c 'CREATE DATABASE r37e_oauth_legacy TEMPLATE r37e_oauth' >>setup.log 2>&1
psql -d r37e_oauth_legacy -c "INSERT INTO civilization_auth.account(account_id,civilization_id) VALUES('10000000-0000-4000-8000-000000000009','legacy-fixture'); INSERT INTO civilization_auth.session(account_id,token_hash,login_method,expires_at) VALUES('10000000-0000-4000-8000-000000000009',repeat('9',64),'google',clock_timestamp()+interval '1 hour');" >>setup.log 2>&1
if psql -d r37e_oauth_legacy -c "SET ROLE civilization_auth_owner; SET civilization.auth_oauth_session_approved='yes'" -f oauth-session.sql >expected-deny.log 2>&1; then echo HOLD=LEGACY_INSTALL_ACCEPTED; exit 2; fi
grep -q 'OAUTH_LEGACY_SESSION_MIGRATION_REQUIRED' expected-deny.log
[[ $(psql -d r37e_oauth_legacy -c "SELECT NOT EXISTS(SELECT 1 FROM information_schema.columns WHERE table_schema='civilization_auth' AND table_name='session' AND column_name='oauth_binding_id')") == t ]]
psql -d r37e_oauth -c "SET ROLE civilization_auth_owner; SET civilization.auth_oauth_session_approved='yes'" -f oauth-session.sql >>setup.log 2>&1
if psql -d r37e_oauth -c "SET ROLE civilization_auth_owner; SET civilization.auth_oauth_session_approved='yes'" -f oauth-session.sql >expected-deny.log 2>&1; then echo HOLD=REINSTALL_ACCEPTED; exit 2; fi
echo INSTALL_GATE_LEGACY_ROLLBACK=PASS
phase=phase_one
psql -d r37e_oauth -f phase-one.sql >phase-one.log 2>&1
for m in APPROVED_MAPPING_AND_ID_PRESERVATION ISSUANCE_ROTATION_REPLAY_ACL EXISTING_HANDOFF_AND_PERSONA_LOCK; do grep -Fx "$m=PASS" phase-one.log; done
phase=race
psql -d r37e_oauth -c "SET ROLE civilization_auth_owner; SELECT civilization_auth.approve_oauth_binding_v1('10000000-0000-4000-8000-000000000002','existing-second-id','google',repeat('e',64),repeat('f',64),gen_random_uuid());" >race.log 2>&1
# Two independent client connections, same proof, different token hashes.
set +e
psql -d r37e_oauth -c "SET ROLE civilization_auth_oauth_issuer_v1; SELECT civilization_auth.rotate_oauth_session_v1('google',repeat('e',64),repeat('a',64),clock_timestamp(),repeat('b',64),3600,gen_random_uuid(),NULL);" >race-a.log 2>&1 & a=$!
psql -d r37e_oauth -c "SET ROLE civilization_auth_oauth_issuer_v1; SELECT civilization_auth.rotate_oauth_session_v1('google',repeat('e',64),repeat('a',64),clock_timestamp(),repeat('c',64),3600,gen_random_uuid(),NULL);" >race-b.log 2>&1 & b=$!
wait "$a"; ra=$?; wait "$b"; rb=$?; set -e
if ((ra==0 && rb!=0)); then grep -q 'duplicate key value' race-b.log; elif ((rb==0 && ra!=0)); then grep -q 'duplicate key value' race-a.log; else cat race-a.log race-b.log >>race.log; echo HOLD=PROOF_COLLISION; exit 2; fi
[[ $(psql -d r37e_oauth -c "SELECT count(*) FROM civilization_auth.oauth_login_proof_v1 WHERE proof_sha256=repeat('a',64)") == 1 ]]
[[ $(psql -d r37e_oauth -c "SELECT count(*) FROM civilization_auth.session WHERE token_hash IN (repeat('b',64),repeat('c',64))") == 1 ]]
echo TWO_PROCESS_PROOF_COLLISION=PASS
# First transaction holds the account lock; independent revocation must serialize behind it.
cat > race-issue.sql <<'SQL'
BEGIN;
SET ROLE civilization_auth_oauth_issuer_v1;
SELECT civilization_auth.rotate_oauth_session_v1('google',repeat('e',64),repeat('b',64),clock_timestamp(),repeat('d',64),3600,gen_random_uuid(),NULL);
\! touch issued-in-transaction
SELECT pg_sleep(2);
COMMIT;
SQL
psql -d r37e_oauth -f race-issue.sql >race-issue.log 2>&1 & a=$!
for ((i=0;i<100;i++)); do [[ ! -f issued-in-transaction ]] || break; sleep .05; done
if [[ ! -f issued-in-transaction ]]; then wait "$a" || :; cat race-issue.log >>race.log; exit 2; fi
psql -d r37e_oauth -c "SET ROLE civilization_auth_owner; SELECT civilization_auth.revoke_oauth_binding_v1((SELECT binding_id FROM civilization_auth.oauth_binding WHERE provider_code='google' AND provider_subject_hash=repeat('e',64)),'10000000-0000-4000-8000-000000000002',repeat('a',64),gen_random_uuid());" >>race.log 2>&1
wait "$a" || { cat race-issue.log >>race.log; exit 2; }
[[ $(psql -d r37e_oauth -c "SELECT count(*) FROM civilization_auth.session WHERE account_id='10000000-0000-4000-8000-000000000002' AND revoked_at IS NULL") == 0 ]]
[[ $(psql -d r37e_oauth -c "SELECT count(*) FROM civilization_auth.session WHERE token_hash=repeat('d',64) AND revoked_at IS NOT NULL") == 1 ]]
echo ISSUE_REVOKE_SERIALIZATION=PASS
phase=phase_two
psql -d r37e_oauth -f phase-two.sql >phase-two.log 2>&1
grep -Fx 'REVOCATION_CASCADE_AND_OS_DENIAL=PASS' phase-two.log
grep -Fx 'DISABLED_ACCOUNT_REVOCATION=PASS' phase-two.log
phase=restart
snapshot(){ psql -d r37e_oauth -c "SELECT md5(string_agg(row, E'\\n' ORDER BY row)) FROM (SELECT to_jsonb(x)::text row FROM civilization_auth.session x UNION ALL SELECT to_jsonb(x)::text FROM civilization_auth.oauth_binding x UNION ALL SELECT to_jsonb(x)::text FROM civilization_auth.oauth_login_proof_v1 x UNION ALL SELECT to_jsonb(x)::text FROM civilization_auth.oauth_binding_approval_v1 x UNION ALL SELECT to_jsonb(x)::text FROM civilization_auth.oauth_binding_revocation_v1 x UNION ALL SELECT to_jsonb(x)::text FROM civilization_auth.auth_audit_event x) q"; }
before=$(snapshot); [[ $before =~ ^[a-f0-9]{32}$ ]]
"$pgbin/pg_ctl" -D "$PWD/db" -m fast -w stop >restart.log 2>&1; started=0
"$pgbin/pg_ctl" -D "$PWD/db" -l "$PWD/postgres.log" -w start >>restart.log 2>&1; started=1
[[ $(snapshot) == "$before" ]]
echo RESTART_EXACT_ROWS=PASS
[[ $(psql -d r37e_oauth -c "SET ROLE civilization_auth_runtime; SELECT count(*) FROM civilization_auth.resolve_session(repeat('5',64))") == 0 ]]
[[ $(psql -d r37e_oauth -c "SET ROLE civilization_auth_runtime; SELECT count(*) FROM civilization_auth.resolve_session(repeat('7',64))") == 1 ]]
echo RESTART_SESSION_STATE=PASS
printf 'PG17_OAUTH_SESSION=PASS_ISOLATED\n'
