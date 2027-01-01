#!/usr/bin/env bash
set -Eeuo pipefail
umask 077
export LC_ALL=C
cd "$1"
pgbin="$PWD/pgbin"
for c in postgres initdb pg_ctl psql; do [[ -x "$pgbin/$c" ]] && "$pgbin/$c" --version | grep -Eq '17\.11([[:space:]]|$)' || { echo "HOLD=PG17_$c"; exit 2; }; done
command -v openssl >/dev/null
nodebin=$(command -v node || :)
[[ -n "$nodebin" ]] || { echo HOLD=NODE_MISSING; exit 2; }
# Use only an existing pg package at an explicit deployment location. Never install packages.
pgmod=''
for d in /home/civilization/03.civilization-development/01.civilization-os/civilization-os-web /home/civilization/.r28-day/03.civilization-development/01.civilization-os/civilization-os-web /home/civilization/03.civilization-development/00.civilization-deployment/civilization-event-worker /home/civilization/.r28-day/03.civilization-development/00.civilization-deployment/civilization-event-worker; do
  [[ -f "$d/node_modules/pg/package.json" ]] || continue
  pgmod=$("$nodebin" -e 'const fs=require("fs"),p=require("path"),d=process.argv[1];try{const root=fs.realpathSync(p.join(d,"node_modules/pg")),v=JSON.parse(fs.readFileSync(p.join(root,"package.json"),"utf8")).version;if(!["8.16.3","8.23.1"].includes(v))process.exit(2);const f=require.resolve(root);if(!f.startsWith(root+"/"))process.exit(2);if(typeof require(f).Client!=="function")process.exit(2);process.stdout.write(f)}catch{process.exit(2)}' "$d") || { echo HOLD=EXISTING_PG_PACKAGE_VERSION_OR_LOAD; exit 2; }
  [[ -z "$pgmod" ]] || break
done
[[ -n "$pgmod" ]] || { echo HOLD=EXISTING_NODE_PG_NOT_FOUND; exit 2; }
echo EXISTING_NODE_PG=PASS
"$nodebin" -e 'console.log("NODE="+process.version); console.log("PG_CLIENT="+require(process.argv[1]).Client.name)' "$pgmod"
[[ $(df -Pk . | awk 'END{print $4}') -ge 262144 ]] || { echo HOLD=DISK; exit 2; }
[[ $(awk '/MemAvailable:/{print $2}' /proc/meminfo) -ge 131072 ]] || { echo HOLD=MEMORY; exit 2; }
mkdir -m 700 socket
sock="$PWD/socket"
port=$("$nodebin" -e 'const s=require("net").createServer();s.listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close()})')
[[ $port =~ ^[0-9]+$ ]]
started=0
cleanup(){ rc=$?; trap - EXIT; if [[ $started == 1 ]]; then if "$pgbin/pg_ctl" -D "$PWD/db" -m immediate -w stop >stop.log 2>&1; then echo ISOLATED_CLUSTER_STOP=PASS; else echo HOLD=ISOLATED_CLUSTER_STOP_FAILED; exit 99; fi; fi; if [[ $rc != 0 ]]; then echo "HOLD=REMOTE_TEST_FAILED_$rc"; fi; exit "$rc"; }
trap cleanup EXIT
trap 'echo "REMOTE_TEST_ERROR_LINE=$LINENO"' ERR
trap 'exit 130' INT; trap 'exit 143' TERM HUP
"$pgbin/initdb" -D db -U civilization --encoding=UTF8 --locale=C --auth-local=trust --auth-host=scram-sha-256 >init.log 2>&1
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' -keyout server.key -out server.crt >cert.log 2>&1
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=wrong -keyout wrong.key -out wrong.crt >>cert.log 2>&1
chmod 600 server.key wrong.key
cat >> db/postgresql.conf <<CONF
listen_addresses='127.0.0.1'
port=$port
unix_socket_directories='$sock'
unix_socket_permissions=0700
ssl=on
ssl_cert_file='$PWD/server.crt'
ssl_key_file='$PWD/server.key'
shared_buffers='16MB'
max_connections=16
log_statement='none'
CONF
cat > db/pg_hba.conf <<HBA
local all civilization trust
hostssl r37e_flow r37e_flow_login,r37e_admit_login,r37e_life_login,r37e_coordmaint_login,r37e_flowmaint_login,r37e_atomicpw_login,r37e_atomicoa_login,r37e_atomicsu_login,r37e_atomicre_login,r37e_support_login,r37e_epochapprove_login,r37e_epochconsume_login,r37e_entry_login,r37e_deliveryack_login,r37e_deliveryrecover_login,r37e_epochstatus_login,r37e_recapprove_login 127.0.0.1/32 scram-sha-256
HBA
"$pgbin/pg_ctl" -D "$PWD/db" -l "$PWD/postgres.log" -w start >start.log 2>&1
started=1
psql(){ "$pgbin/psql" -X -qAt -v ON_ERROR_STOP=1 -h "$sock" -p "$port" -U civilization "$@"; }
psql -d postgres -c 'CREATE ROLE civilization_auth_owner NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_runtime NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_oauth_issuer_v1 NOLOGIN NOINHERIT; CREATE ROLE civilization_oauth_flow_owner NOLOGIN NOINHERIT; CREATE ROLE civilization_oauth_flow_runtime_v1 NOLOGIN NOINHERIT;' >setup.log 2>&1
psql -d postgres -c 'CREATE DATABASE r37e_flow OWNER civilization_auth_owner' >>setup.log 2>&1
while read -r f gate; do
 psql -d r37e_flow -c "SET ROLE civilization_auth_owner; SET civilization.$gate='yes'" -f "baseline/$f" >>setup.log 2>&1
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
psql -d r37e_flow -c "SET ROLE civilization_auth_owner; SET civilization.auth_oauth_session_approved='yes'" -f oauth-session.sql >>setup.log 2>&1
echo OAUTH_BASELINE_INSTALL=PASS
psql -d r37e_flow -c 'CREATE SCHEMA civilization_oauth_flow AUTHORIZATION civilization_oauth_flow_owner; REVOKE ALL ON SCHEMA civilization_oauth_flow FROM PUBLIC;' >>setup.log 2>&1
if psql -d r37e_flow -c 'SET ROLE civilization_oauth_flow_owner' -f oauth-flow.sql >deny.log 2>&1; then echo HOLD=UNAPPROVED_INSTALL; exit 2; fi
grep -q OAUTH_FLOW_INSTALL_DENIED deny.log
[[ $(psql -d r37e_flow -c "SELECT to_regclass('civilization_oauth_flow.request_v1') IS NULL") == t ]]
if ! psql -d r37e_flow -c "SET ROLE civilization_oauth_flow_owner; SET civilization.oauth_flow_install_approved='yes'" -f oauth-flow.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if psql -d r37e_flow -c "SET ROLE civilization_oauth_flow_owner; SET civilization.oauth_flow_install_approved='yes'" -f oauth-flow.sql >deny.log 2>&1; then echo HOLD=REINSTALL; exit 2; fi
echo FLOW_INSTALL_GATE_AND_ROLLBACK=PASS
psql -d r37e_flow -c 'CREATE ROLE civilization_auth_coord_owner NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_coord_admit_v1 NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_coord_lifecycle_v1 NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_coord_maintenance_v1 NOLOGIN NOINHERIT; CREATE ROLE civilization_oauth_flow_maintenance_v1 NOLOGIN NOINHERIT; CREATE SCHEMA civilization_auth_coord AUTHORIZATION civilization_auth_coord_owner; REVOKE ALL ON SCHEMA civilization_auth_coord FROM PUBLIC;' >>setup.log 2>&1
if psql -d r37e_flow -c 'SET ROLE civilization_auth_coord_owner' -f auth-coordination.sql >deny.log 2>&1; then echo HOLD=COORD_UNAPPROVED; exit 2; fi
grep -q AUTH_COORD_INSTALL_DENIED deny.log
[[ $(psql -d r37e_flow -c "SELECT to_regclass('civilization_auth_coord.browser_v1') IS NULL") == t ]]
if ! psql -d r37e_flow -c "SET ROLE civilization_auth_coord_owner; SET civilization.auth_coord_install_approved='yes'" -f auth-coordination.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if psql -d r37e_flow -c "SET ROLE civilization_auth_coord_owner; SET civilization.auth_coord_install_approved='yes'" -f auth-coordination.sql >deny.log 2>&1; then echo HOLD=COORD_REINSTALL; exit 2; fi
if psql -d r37e_flow -c 'SET ROLE civilization_oauth_flow_owner' -f flow-maintenance.sql >deny.log 2>&1; then echo HOLD=MAINT_UNAPPROVED; exit 2; fi
grep -q FLOW_MAINT_INSTALL_DENIED deny.log
if ! psql -d r37e_flow -c "SET ROLE civilization_oauth_flow_owner; SET civilization.oauth_flow_maintenance_approved='yes'" -f flow-maintenance.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if psql -d r37e_flow -c "SET ROLE civilization_oauth_flow_owner; SET civilization.oauth_flow_maintenance_approved='yes'" -f flow-maintenance.sql >deny.log 2>&1; then echo HOLD=MAINT_REINSTALL; exit 2; fi
echo COORD_INSTALL_ROLLBACK=PASS
# Verify migration rejection before granting any new login credentials.
psql -d r37e_flow -c 'CREATE ROLE civilization_auth_atomic_password_v1 NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_atomic_oauth_v1 NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_atomic_signup_v1 NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_atomic_recovery_v1 NOLOGIN NOINHERIT;' >>setup.log 2>&1
if psql -d r37e_flow -f auth-atomic-owner.sql >deny.log 2>&1; then echo HOLD=ATOMIC_UNAPPROVED; exit 2; fi
grep -q AUTH_ATOMIC_INSTALL_DENIED deny.log
[[ $(psql -d r37e_flow -c "SELECT to_regclass('civilization_auth.atomic_receipt_v1') IS NULL") == t ]]
psql -d r37e_flow -c "SELECT civilization_auth_coord.open_v1(repeat('f',64))" >>setup.log 2>&1
if psql -d r37e_flow -c "SET civilization.auth_atomic_owner_approved='yes'" -f auth-atomic-owner.sql >deny.log 2>&1; then echo HOLD=ATOMIC_LEGACY_EPOCH; exit 2; fi
grep -q AUTH_ATOMIC_LEGACY_EPOCH_DENIED deny.log
[[ $(psql -d r37e_flow -c "SELECT to_regclass('civilization_auth.atomic_receipt_v1') IS NULL AND has_function_privilege('civilization_auth_runtime','civilization_auth.rotate_password_session(uuid,uuid,text,integer,uuid,text)','EXECUTE')") == t ]]
# Delete only the intentionally planted test epoch in this isolated DB.
psql -d r37e_flow -c "DELETE FROM civilization_auth_coord.browser_v1 WHERE epoch=repeat('f',64) AND phase='ready'" >>setup.log 2>&1
if ! psql -d r37e_flow -c "SET civilization.auth_atomic_owner_approved='yes'" -f auth-atomic-owner.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if psql -d r37e_flow -c "SET civilization.auth_atomic_owner_approved='yes'" -f auth-atomic-owner.sql >deny.log 2>&1; then echo HOLD=ATOMIC_REINSTALL; exit 2; fi
grep -q AUTH_ATOMIC_ALREADY_INSTALLED deny.log
echo ATOMIC_INSTALL_ROLLBACK_AND_LEGACY_GATE=PASS
psql -d r37e_flow -c 'CREATE ROLE civilization_auth_epoch_approver_v1 NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_epoch_consumer_v1 NOLOGIN NOINHERIT;' >>setup.log 2>&1
if psql -d r37e_flow -c 'SET ROLE civilization_auth_coord_owner' -f auth-epoch-authority.sql >deny.log 2>&1; then echo HOLD=EPOCH_UNAPPROVED; exit 2; fi
grep -q AUTH_EPOCH_INSTALL_DENIED deny.log
[[ $(psql -d r37e_flow -c "SELECT to_regclass('civilization_auth_coord.epoch_approval_v1') IS NULL") == t ]]
psql -d r37e_flow -c "SELECT civilization_auth_coord.open_v1(repeat('f',64))" >>setup.log 2>&1
if psql -d r37e_flow -c "SET ROLE civilization_auth_coord_owner; SET civilization.auth_epoch_authority_approved='yes'" -f auth-epoch-authority.sql >deny.log 2>&1; then echo HOLD=EPOCH_LEGACY; exit 2; fi
grep -q AUTH_EPOCH_LEGACY_DENIED deny.log
[[ $(psql -d r37e_flow -c "SELECT to_regclass('civilization_auth_coord.epoch_approval_v1') IS NULL AND has_function_privilege('civilization_auth_coord_lifecycle_v1','civilization_auth_coord.open_v1(text)','EXECUTE')") == t ]]
psql -d r37e_flow -c "DELETE FROM civilization_auth_coord.browser_v1 WHERE epoch=repeat('f',64) AND phase='ready'" >>setup.log 2>&1
# Compile and apply the complete migration in a separate transaction, then roll back.
# Exact canonical input is manifest checked; only the final COMMIT is replaced.
[[ $(grep -cx 'COMMIT;' auth-epoch-authority.sql) == 1 && $(tail -n1 auth-epoch-authority.sql) == 'COMMIT;' ]]
sed '$s/^COMMIT;$/ROLLBACK;/' auth-epoch-authority.sql > epoch-ddl-rehearsal.sql
if ! psql -d r37e_flow -c "SET ROLE civilization_auth_coord_owner; SET civilization.auth_epoch_authority_approved='yes'" -f epoch-ddl-rehearsal.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
[[ $(psql -d r37e_flow -c "SELECT to_regclass('civilization_auth_coord.epoch_approval_v1') IS NULL AND to_regprocedure('civilization_auth_coord.approve_epoch_v1(text,text,text,text)') IS NULL AND to_regprocedure('civilization_auth_coord.inspect_epoch_v1(text)') IS NULL AND to_regprocedure('civilization_auth_coord.consume_epoch_v1(text,text,text,text)') IS NULL AND has_function_privilege('civilization_auth_coord_lifecycle_v1','civilization_auth_coord.open_v1(text)','EXECUTE')") == t ]]
echo EPOCH_FULL_DDL_ROLLBACK_REHEARSAL=PASS
if ! psql -d r37e_flow -c "SET ROLE civilization_auth_coord_owner; SET civilization.auth_epoch_authority_approved='yes'" -f auth-epoch-authority.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if psql -d r37e_flow -c "SET ROLE civilization_auth_coord_owner; SET civilization.auth_epoch_authority_approved='yes'" -f auth-epoch-authority.sql >deny.log 2>&1; then echo HOLD=EPOCH_REINSTALL; exit 2; fi
grep -q AUTH_EPOCH_ALREADY_INSTALLED deny.log
echo EPOCH_INSTALL_ROLLBACK_AND_LEGACY_GATE=PASS
if psql -d r37e_flow -f auth-atomic-logout.sql >deny.log 2>&1; then echo HOLD=LOGOUT_UNAPPROVED; exit 2; fi
[[ $(psql -d r37e_flow -c "SELECT to_regprocedure('civilization_auth.atomic_logout_v1(text,uuid)') IS NULL") == t ]]
sed '$s/^COMMIT;$/ROLLBACK;/' auth-atomic-logout.sql >logout-rehearsal.sql
if ! psql -d r37e_flow -c "SET civilization.auth_atomic_logout_approved='yes'" -f logout-rehearsal.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
[[ $(psql -d r37e_flow -c "SELECT to_regprocedure('civilization_auth.atomic_logout_v1(text,uuid)') IS NULL AND to_regclass('civilization_auth.atomic_receipt_session_hash_v1') IS NULL AND has_function_privilege('civilization_auth_runtime','civilization_auth.revoke_session(text,uuid)','EXECUTE')") == t ]]
if ! psql -d r37e_flow -c "SET civilization.auth_atomic_logout_approved='yes'" -f auth-atomic-logout.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if psql -d r37e_flow -c "SET civilization.auth_atomic_logout_approved='yes'" -f auth-atomic-logout.sql >deny.log 2>&1; then echo HOLD=LOGOUT_REINSTALL; exit 2; fi
echo LOGOUT_INSTALL_AND_ROLLBACK=PASS
if psql -d r37e_flow -f auth-inactive-retirement.sql >deny.log 2>&1; then echo HOLD=INACTIVE_UNAPPROVED; exit 2; fi
grep -q AUTH_INACTIVE_INSTALL_DENIED deny.log
[[ $(psql -d r37e_flow -c "SELECT to_regprocedure('civilization_auth_coord.retire_inactive_batch_v1(integer)') IS NULL") == t ]]
sed '$s/^COMMIT;$/ROLLBACK;/' auth-inactive-retirement.sql >inactive-rehearsal.sql
if ! psql -d r37e_flow -c "SET civilization.auth_inactive_retirement_approved='yes'" -f inactive-rehearsal.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
[[ $(psql -d r37e_flow -c "SELECT to_regprocedure('civilization_auth_coord.retire_inactive_batch_v1(integer)') IS NULL AND to_regprocedure('civilization_auth.retire_if_inactive_v1(text,text,text)') IS NULL AND NOT EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='civilization_auth_coord.browser_v1'::regclass AND attname='maintenance_due' AND NOT attisdropped)") == t ]]
if ! psql -d r37e_flow -c "SET civilization.auth_inactive_retirement_approved='yes'" -f auth-inactive-retirement.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if psql -d r37e_flow -c "SET civilization.auth_inactive_retirement_approved='yes'" -f auth-inactive-retirement.sql >deny.log 2>&1; then echo HOLD=INACTIVE_REINSTALL; exit 2; fi
grep -q AUTH_INACTIVE_ALREADY_INSTALLED deny.log
echo INACTIVE_INSTALL_AND_ROLLBACK=PASS
psql -d r37e_flow -c 'CREATE ROLE civilization_auth_epoch_entry_v1 NOLOGIN NOINHERIT' >>setup.log 2>&1
if psql -d r37e_flow -c 'SET ROLE civilization_auth_coord_owner' -f public-next/auth-public-entry.sql >deny.log 2>&1; then echo HOLD=ENTRY_UNAPPROVED; exit 2; fi
grep -q AUTH_PUBLIC_ENTRY_INSTALL_DENIED deny.log
sed '$s/^COMMIT;$/ROLLBACK;/' public-next/auth-public-entry.sql >entry-rehearsal.sql
if ! psql -d r37e_flow -c "SET ROLE civilization_auth_coord_owner; SET civilization.auth_public_entry_approved='yes'" -f entry-rehearsal.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
[[ $(psql -d r37e_flow -c "SELECT to_regprocedure('civilization_auth_coord.admit_epoch_entry_v1(text,text,text,bigint)') IS NULL") == t ]]
if ! psql -d r37e_flow -c "SET ROLE civilization_auth_coord_owner; SET civilization.auth_public_entry_approved='yes'" -f public-next/auth-public-entry.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if psql -d r37e_flow -c "SET ROLE civilization_auth_coord_owner; SET civilization.auth_public_entry_approved='yes'" -f public-next/auth-public-entry.sql >deny.log 2>&1; then echo HOLD=ENTRY_REINSTALL; exit 2; fi
grep -q AUTH_PUBLIC_ENTRY_ALREADY_INSTALLED deny.log
echo ENTRY_INSTALL_AND_ROLLBACK=PASS
psql -d r37e_flow -c 'CREATE ROLE civilization_auth_account_ack_v1 NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_account_recovery_v1 NOLOGIN NOINHERIT;' >>setup.log 2>&1
if psql -d r37e_flow -f account-next/auth-account-fence.sql >deny.log 2>&1; then echo HOLD=ACCOUNT_UNAPPROVED; exit 2; fi
grep -q ACCOUNT_FENCE_INSTALL_DENIED deny.log
[[ $(psql -d r37e_flow -c "SELECT to_regclass('civilization_auth.account_delivery_v1') IS NULL") == t ]]
sed '$s/^COMMIT;$/ROLLBACK;/' account-next/auth-account-fence.sql >account-rehearsal.sql
if ! psql -d r37e_flow -c "SET civilization.auth_account_fence_approved='yes'" -f account-rehearsal.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if ! result=$(psql -d r37e_flow -c "SELECT to_regclass('civilization_auth.account_delivery_v1') IS NULL AND to_regclass('civilization_auth.account_delivery_resolution_v1') IS NULL AND to_regprocedure('civilization_auth.capture_account_delivery_v1()') IS NULL AND to_regprocedure('civilization_auth.ack_account_delivery_v1(text,uuid)') IS NULL AND to_regprocedure('civilization_auth.recover_account_delivery_v1(uuid,uuid)') IS NULL AND to_regprocedure('civilization_auth.recover_unissued_v1(text,text,uuid)') IS NULL AND NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='civilization_auth.atomic_receipt_v1'::regclass AND tgname='account_delivery_capture_v1') AND has_function_privilege('civilization_auth_atomic_recovery_v1','civilization_auth.atomic_recover_v1(text,text,uuid)','EXECUTE')" 2>account-gate.err); then echo HOLD=ACCOUNT_ROLLBACK_GATE_FAILED; grep -E 'ERROR:|CONTEXT:' account-gate.err | tail -3 | cut -c1-180 || :; exit 2; fi
[[ $result == t ]] || { echo HOLD=ACCOUNT_ROLLBACK_EVIDENCE_MISMATCH; exit 2; }
echo ACCOUNT_DDL_ROLLBACK_PROOF=PASS
if ! psql -d r37e_flow -c "SET civilization.auth_account_fence_approved='yes'" -f account-next/auth-account-fence.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if psql -d r37e_flow -c "SET civilization.auth_account_fence_approved='yes'" -f account-next/auth-account-fence.sql >deny.log 2>&1; then echo HOLD=ACCOUNT_REINSTALL; exit 2; fi
grep -q ACCOUNT_FENCE_ALREADY_INSTALLED deny.log
echo ACCOUNT_INSTALL_AND_ROLLBACK=PASS
psql -d r37e_flow -c 'CREATE ROLE civilization_auth_epoch_status_v1 NOLOGIN NOINHERIT; CREATE ROLE civilization_auth_recovery_approval_v2 NOLOGIN NOINHERIT;' >>setup.log 2>&1
if psql -d r37e_flow -f final-next/auth-recovery-boundary.sql >deny.log 2>&1; then echo HOLD=RECOVERY_BOUNDARY_UNAPPROVED; exit 2; fi
grep -q RECOVERY_BOUNDARY_INSTALL_DENIED deny.log
sed '$s/^COMMIT;$/ROLLBACK;/' final-next/auth-recovery-boundary.sql >recovery-rehearsal.sql
if ! psql -d r37e_flow -c "SET civilization.auth_recovery_boundary_approved='yes'" -f recovery-rehearsal.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
[[ $(psql -d r37e_flow -c "SELECT to_regclass('civilization_auth.recovery_approval_v2') IS NULL AND to_regprocedure('civilization_auth_coord.browser_status_v1(text)') IS NULL AND to_regprocedure('civilization_auth.consume_account_recovery_v2(text,uuid)') IS NULL AND has_function_privilege('civilization_auth_account_recovery_v1','civilization_auth.recover_account_delivery_v1(uuid,uuid)','EXECUTE')") == t ]]
if ! psql -d r37e_flow -c "SET civilization.auth_recovery_boundary_approved='yes'" -f final-next/auth-recovery-boundary.sql >>setup.log 2>&1; then grep -E 'ERROR:|CONTEXT:' setup.log | tail -4 | cut -c1-180; exit 2; fi
if psql -d r37e_flow -c "SET civilization.auth_recovery_boundary_approved='yes'" -f final-next/auth-recovery-boundary.sql >deny.log 2>&1; then echo HOLD=RECOVERY_BOUNDARY_REINSTALL; exit 2; fi
grep -q RECOVERY_BOUNDARY_ALREADY_INSTALLED deny.log
echo RECOVERY_BOUNDARY_INSTALL_ROLLBACK=PASS
for pair in epochstatus:civilization_auth_epoch_status_v1 recapprove:civilization_auth_recovery_approval_v2 deliveryack:civilization_auth_account_ack_v1 deliveryrecover:civilization_auth_account_recovery_v1 entry:civilization_auth_epoch_entry_v1 admit:civilization_auth_coord_admit_v1 life:civilization_auth_coord_lifecycle_v1 atomicpw:civilization_auth_atomic_password_v1 atomicoa:civilization_auth_atomic_oauth_v1 atomicsu:civilization_auth_atomic_signup_v1 atomicre:civilization_auth_atomic_recovery_v1 support:civilization_auth_runtime epochapprove:civilization_auth_epoch_approver_v1 epochconsume:civilization_auth_epoch_consumer_v1 coordmaint:civilization_auth_coord_maintenance_v1; do
  k=${pair%%:*}; role=${pair#*:}; secret=$(openssl rand -hex 32)
  printf "CREATE ROLE r37e_%s_login LOGIN NOINHERIT PASSWORD '%s';\nGRANT %s TO r37e_%s_login WITH ADMIN FALSE, INHERIT FALSE, SET TRUE;\n" "$k" "$secret" "$role" "$k" | psql -d r37e_flow >>setup.log 2>&1
  printf '%s %s\n' "$k" "$secret" >>coord-secrets
  unset secret
done
"$nodebin" -e 'const fs=require("fs");const [pgModule,port,socket,psql]=process.argv.slice(1);const passwords=Object.fromEntries(fs.readFileSync("coord-secrets","utf8").trim().split("\n").map(s=>s.split(" ")));fs.writeFileSync("coord-config.json",JSON.stringify({pgModule,port:Number(port),socket,psql,passwords}),{mode:0o600})' "$pgmod" "$port" "$sock" "$pgbin/psql"
rm coord-secrets
"$nodebin" --dns-result-order=ipv4first final-next/real-recovery-boundary.mjs
"$pgbin/pg_ctl" -D "$PWD/db" -m fast -w stop >atomic-restart.log 2>&1; started=0
"$pgbin/pg_ctl" -D "$PWD/db" -l "$PWD/postgres.log" -w start >>atomic-restart.log 2>&1; started=1
"$nodebin" --dns-result-order=ipv4first final-next/real-recovery-boundary.mjs restart
echo PG17_RECOVERY_BOUNDARY=PASS_ISOLATED
