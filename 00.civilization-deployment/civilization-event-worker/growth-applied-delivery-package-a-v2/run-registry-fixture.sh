# Source after the verified old R36 cluster has stopped; reuse its private socket path.
phase=r37c_registry_storage
[[ -d $work/db && ! -L $work/db && ! -e $work/db/postmaster.pid && ! -e $work/db-r36 ]]
mv -- "$work/db" "$work/db-r36"
initdb -D "$work/db" -U postgres --auth-local=trust --auth-host=scram-sha-256 --no-locale -E UTF8 > "$work/registry-init.log" 2>&1
cat >> "$work/db/postgresql.conf" <<CONF
listen_addresses = ''
unix_socket_directories = '$work/s'
unix_socket_permissions = 0700
port = $port
shared_buffers = '16MB'
max_connections = 12
log_min_error_statement = panic
CONF
pg_ctl -D "$work/db" -l "$work/registry-server.log" -w start
reg_psql(){ psql -X -w -q -v ON_ERROR_STOP=1 -h "$work/s" -p "$port" -U postgres "$@"; }
[[ $(reg_psql -d postgres -At -c "SELECT current_setting('data_directory')||'|'||current_setting('listen_addresses')||'|'||current_setting('server_version_num')||'|'||current_user||'|'||(inet_server_addr() IS NULL)::text") == "$work/db||170011|postgres|true" ]]
reg_psql -d postgres -c 'CREATE DATABASE r37c_registry_fixture'
reg(){ reg_psql -d r37c_registry_fixture "$@"; }
reg_approved(){ reg -c "SET personaos.r37c_registry_fixture_approved='yes'" -c "SET personaos.r37c_registry_storage_install_approved='yes'" "$@"; }
regdir="$stage/r37c/growth-applied-delivery-key-registry-storage-v1"
reg_approved -f "$regdir/fixture-baseline.sql" > "$work/registry-baseline.log" 2>&1 || { echo R37C_REGISTRY_BASELINE_FAILED; tail -8 "$work/registry-baseline.log"; exit 1; }
# Preexisting unaffected legacy row and revocation record, not a production dump.
legacy_pub=$(node -e 'const {generateKeyPairSync}=require("node:crypto");console.log(generateKeyPairSync("ed25519").publicKey.export({format:"der",type:"spki"}).toString("base64"))')
[[ $legacy_pub =~ ^[A-Za-z0-9+/]{59}=$ ]]
reg -c "SELECT personaos.register_signing_key('legacy-preexisting','ed25519','$legacy_pub',false); INSERT INTO personaos.revocation_list(revocation_id,kind,reason) VALUES('aaaaaaaa-0000-4000-8000-000000000099','PACK','fixture-baseline');" >/dev/null
reg_old_rows(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT to_jsonb(k) FROM personaos.signing_key_registry k WHERE signing_key_id='legacy-preexisting'),(SELECT to_jsonb(r) FROM personaos.revocation_list r WHERE revocation_id='aaaaaaaa-0000-4000-8000-000000000099'))::text,'UTF8')),'hex')"; }
reg_old_acl(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(jsonb_build_array(c.relname,a.grantor,a.grantee,a.privilege_type,a.is_grantable) ORDER BY c.relname,a.grantor,a.grantee,a.privilege_type) FROM pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) a WHERE c.oid IN ('personaos.signing_key_registry'::regclass,'personaos.revocation_list'::regclass) AND a.grantee<>'persona_r37c_key_storage_owner_v1'::regrole),(SELECT jsonb_agg(to_jsonb(p) ORDER BY p.oid) FROM pg_policy p WHERE polrelid='personaos.revocation_list'::regclass AND polname='revocation_list_public_read'),(SELECT jsonb_agg(to_jsonb(p)-'prosrc' ORDER BY p.oid) FROM pg_proc p WHERE p.oid IN ('personaos.register_signing_key(text,text,text,boolean)'::regprocedure,'personaos.require_manifest_usable(text,text,integer)'::regprocedure)))::text,'UTF8')),'hex')"; }
reg_baseline(){ [[ $(reg -At -c "SELECT to_regnamespace('persona_r37c_keys') IS NULL AND to_regprocedure('personaos.r37c_registry_fingerprint_v1(text,text,text)') IS NULL AND md5((SELECT prosrc FROM pg_proc WHERE oid='personaos.register_signing_key(text,text,text,boolean)'::regprocedure))='84ffda988c7eb3cba8e6508bfec47df4' AND NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid IN ('personaos.signing_key_registry'::regclass,'personaos.revocation_list'::regclass) AND NOT tgisinternal)") == t ]]; }
oldrows=$(reg_old_rows); oldacl=$(reg_old_acl); [[ $oldrows =~ ^[0-9a-f]{64}$ && $oldacl =~ ^[0-9a-f]{64}$ ]]; reg_baseline
if reg -f "$regdir/registry-storage.sql" > "$work/registry-denied.log" 2>&1; then echo R37C_REGISTRY_INSTALL_BYPASS; exit 1; fi
grep -q R37C_REGISTRY_INSTALL_DENIED "$work/registry-denied.log"; reg_baseline
[[ $(reg_old_rows) == "$oldrows" && $(reg_old_acl) == "$oldacl" ]]
echo R37C_REGISTRY_UNAPPROVED_INSTALL_DENIED=PASS
sed '$s/^COMMIT;$/ROLLBACK;/' "$regdir/registry-storage.sql" > "$work/registry-rollback.sql"
[[ $(tail -n1 "$work/registry-rollback.sql") == ROLLBACK\; ]]
reg_approved -f "$work/registry-rollback.sql" > "$work/registry-install.log" 2>&1 || { echo R37C_REGISTRY_ROLLBACK_INSTALL_FAILED; tail -8 "$work/registry-install.log"; exit 1; }
reg_baseline; [[ $(reg_old_rows) == "$oldrows" && $(reg_old_acl) == "$oldacl" ]]
echo R37C_REGISTRY_INSTALL_ROLLBACK=PASS
reg_approved -f "$regdir/registry-storage.sql" > "$work/registry-install.log" 2>&1 || { echo R37C_REGISTRY_INSTALL_FAILED; tail -8 "$work/registry-install.log"; exit 1; }
[[ $(reg -At -c "SELECT (SELECT count(*) FROM pg_class c WHERE c.relnamespace='persona_r37c_keys'::regnamespace AND relkind='r' AND relrowsecurity AND relforcerowsecurity)=3 AND NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='persona_r37c_key_storage_owner_v1'::regrole OR member='persona_r37c_key_storage_owner_v1'::regrole) AND NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role') AND has_schema_privilege(oid,'persona_r37c_keys','USAGE'))") == t ]]
echo R37C_REGISTRY_PRIVATE_ACL=PASS
node "$regdir/registry-storage.fixture.mjs" --emit-fixture "$work/registry-fixture.sql"
reg_approved -At -f "$work/registry-fixture.sql" > "$work/registry-fixture.log" 2>&1 || { echo R37C_REGISTRY_OWNER_FIXTURE_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/registry-fixture.log" | tail -4 | cut -c1-200; exit 1; }
grep -Fxq R37C_REGISTRY_OWNER_FIXTURE=PASS "$work/registry-fixture.log"
echo R37C_REGISTRY_OWNER_FIXTURE=PASS
# A second independently signed authorization. Two simultaneous sessions race the same enrollment.
node "$regdir/registry-storage.fixture.mjs" --emit-fixture "$work/registry-concurrent.sql"
node - "$work/registry-concurrent.sql" "$work" <<'R37C_CONCURRENT_SPLIT'
const fs=require('fs'),a=require('assert/strict'),p=require('path');const [src,dir]=process.argv.slice(2),lines=fs.readFileSync(src,'utf8').split('\n');const hits=lines.filter(x=>x.includes("RAISE EXCEPTION 'R37C_ENROLL_RESULT'"));a.equal(hits.length,1);const first=hits[0];a(first.startsWith('DO $test$ BEGIN IF (persona_r37c_keys.store_verified_enrollment('));const common="BEGIN; SET LOCAL ROLE persona_r37c_key_storage_owner_v1; SET LOCAL statement_timeout='25s';\n"+first+'\nSET CONSTRAINTS ALL IMMEDIATE;\n';fs.writeFileSync(p.join(dir,'registry-a.sql'),common+'SELECT pg_sleep(8);\nCOMMIT;\n',{flag:'wx',mode:0o600});fs.writeFileSync(p.join(dir,'registry-b.sql'),common+'COMMIT;\n',{flag:'wx',mode:0o600});
R37C_CONCURRENT_SPLIT
reg_count(){ reg -At -c 'SELECT count(*) FROM persona_r37c_keys.authorization_consumption'; }
precount=$(reg_count); [[ $precount == 2 ]]
reg -c "SET application_name='r37c_registry_a'" -f "$work/registry-a.sql" > "$work/registry-a.log" 2>&1 &
a_pid=$!; a_ready=0
for ((i=0;i<60;i++)); do
 if [[ $(reg -At -c "SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE application_name='r37c_registry_a' AND wait_event='PgSleep')") == t ]]; then a_ready=1; break; fi
 kill -0 "$a_pid" 2>/dev/null || break; sleep .1
done
if [[ $a_ready != 1 ]]; then wait "$a_pid" || :; echo R37C_REGISTRY_CONCURRENT_A_FAILED; exit 1; fi
reg -c "SET application_name='r37c_registry_b'" -f "$work/registry-b.sql" > "$work/registry-b.log" 2>&1 &
b_pid=$!; b_wait=0
for ((i=0;i<60;i++)); do
 if [[ $(reg -At -c "SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE application_name='r37c_registry_b' AND wait_event_type='Lock' AND wait_event='advisory')") == t ]]; then b_wait=1; break; fi
 kill -0 "$b_pid" 2>/dev/null || break; sleep .1
done
arc=0; brc=0; wait "$a_pid" || arc=$?; wait "$b_pid" || brc=$?
[[ $b_wait == 1 && $arc == 0 && $brc != 0 ]] && grep -q 'ERROR:.*R37C_KEY_AUTHORIZATION_REUSED' "$work/registry-b.log" && [[ $(reg_count) == 3 ]]
echo R37C_REGISTRY_CONCURRENT_SINGLE_CONSUMPTION=PASS
[[ $(reg_old_rows) == "$oldrows" && $(reg_old_acl) == "$oldacl" ]]
echo R37C_REGISTRY_OLD_ROWS_ACL=PASS
reg_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(t) ORDER BY signing_key_id) FROM personaos.signing_key_registry t),(SELECT jsonb_agg(to_jsonb(t) ORDER BY revocation_id) FROM personaos.revocation_list t),(SELECT jsonb_agg(to_jsonb(t) ORDER BY authorization_id) FROM persona_r37c_keys.authorization_consumption t),(SELECT jsonb_agg(to_jsonb(t) ORDER BY key_binding_id) FROM persona_r37c_keys.key_binding t),(SELECT jsonb_agg(to_jsonb(t) ORDER BY key_binding_id) FROM persona_r37c_keys.binding_revocation t),(SELECT jsonb_agg(jsonb_build_array(p.oid,pg_get_functiondef(p.oid),p.proacl,p.proowner) ORDER BY p.oid) FROM pg_proc p WHERE p.pronamespace IN ('persona_r37c_keys'::regnamespace,'personaos'::regnamespace)))::text,'UTF8')),'hex')"; }
# Install and verify new evidence functions without changing saved storage SQL.
eviddir="$stage/r37c/growth-applied-delivery-key-registry-evidence-port-v1"
evid_absent(){ [[ $(reg -At -c "SELECT to_regprocedure('persona_r37c_keys.read_storage_evidence_v1(text,uuid)') IS NULL AND to_regprocedure('persona_r37c_keys.require_storage_fresh_v1(text,uuid)') IS NULL") == t ]]; }
evid_base=$(reg_digest); evid_absent
if reg -f "$eviddir/registry-evidence.sql" > "$work/evidence-install-denied.log" 2>&1; then echo R37C_EVIDENCE_INSTALL_BYPASS; exit 1; fi
grep -q R37C_EVIDENCE_INSTALL_DENIED "$work/evidence-install-denied.log"; evid_absent; [[ $(reg_digest) == "$evid_base" ]]
echo R37C_EVIDENCE_UNAPPROVED_INSTALL_DENIED=PASS
sed '$s/^COMMIT;$/ROLLBACK;/' "$eviddir/registry-evidence.sql" > "$work/evidence-rollback.sql"
[[ $(tail -n1 "$work/evidence-rollback.sql") == ROLLBACK\; ]]
evid_approved(){ reg -c "SET personaos.r37c_registry_evidence_install_approved='yes'" "$@"; }
evid_approved -f "$work/evidence-rollback.sql" > "$work/evidence-install.log" 2>&1 || { echo R37C_EVIDENCE_ROLLBACK_INSTALL_FAILED; tail -8 "$work/evidence-install.log"; exit 1; }
evid_absent; [[ $(reg_digest) == "$evid_base" ]]
echo R37C_EVIDENCE_INSTALL_ROLLBACK=PASS
evid_approved -f "$eviddir/registry-evidence.sql" > "$work/evidence-install.log" 2>&1 || { echo R37C_EVIDENCE_INSTALL_FAILED; tail -8 "$work/evidence-install.log"; exit 1; }
[[ $(reg -At -c "SELECT (SELECT count(*) FROM pg_proc p WHERE p.oid IN ('persona_r37c_keys.read_storage_evidence_v1(text,uuid)'::regprocedure,'persona_r37c_keys.require_storage_fresh_v1(text,uuid)'::regprocedure) AND NOT p.prosecdef AND p.proowner='persona_r37c_key_storage_owner_v1'::regrole)=2 AND NOT EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN ('persona_r37c_keys.read_storage_evidence_v1(text,uuid)'::regprocedure,'persona_r37c_keys.require_storage_fresh_v1(text,uuid)'::regprocedure) AND a.grantee<>'persona_r37c_key_storage_owner_v1'::regrole)") == t ]]
echo R37C_EVIDENCE_PRIVATE_ACL=PASS
evid_precount=$(reg_count); [[ $evid_precount == 3 ]]
node "$stage/r37c/evidence-fixture.mjs" --all "$work/evidence-all.sql" "$work/evidence-restart.sql"
reg -At -f "$work/evidence-all.sql" > "$work/evidence-all.log" 2>&1 || { echo R37C_EVIDENCE_ALL_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/evidence-all.log" | tail -4 | cut -c1-220; exit 1; }
for m in R37C_EVIDENCE_ALL_ROLES=PASS R37C_EVIDENCE_NEGATIVE_READS=PASS; do grep -Fxq "$m" "$work/evidence-all.log"; done
[[ $(reg_count) == 11 ]]; echo R37C_EVIDENCE_ALL_ROLES=PASS; echo R37C_EVIDENCE_NEGATIVE_READS=PASS
node "$stage/r37c/evidence-fixture.mjs" --expiry "$work/evidence-expiry.sql"
reg -At -f "$work/evidence-expiry.sql" > "$work/evidence-expiry.log" 2>&1 || { echo R37C_EVIDENCE_EXPIRY_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/evidence-expiry.log" | tail -4 | cut -c1-220; exit 1; }
grep -Fxq R37C_EVIDENCE_EXPIRY_ROLLBACK=PASS "$work/evidence-expiry.log"; [[ $(reg_count) == 11 ]]; echo R37C_EVIDENCE_EXPIRY_ROLLBACK=PASS
# New management authority storage: same isolated registry database, no production route.
phase=r37c_management_storage
mgdir="$stage/r37c/growth-applied-delivery-key-management-storage-v2"
reg -c 'CREATE ROLE persona_r37c_management_owner_v1 NOLOGIN NOINHERIT' >/dev/null
mg_absent(){ [[ $(reg -At -c "SELECT to_regnamespace('persona_r37c_management') IS NULL AND NOT EXISTS(SELECT 1 FROM pg_policy WHERE polname IN ('r37c_management_consumption_read_v1','r37c_management_binding_read_v1'))") == t ]]; }
mg_approved(){ reg -c "SET personaos.r37c_management_storage_install_approved='yes'" "$@"; }
mg_old=$(reg_digest); mg_absent
if reg -f "$mgdir/management-storage.sql" > "$work/management-denied.log" 2>&1; then echo R37C_MANAGEMENT_INSTALL_BYPASS; exit 1; fi
grep -q R37C_MANAGEMENT_INSTALL_DENIED "$work/management-denied.log"; mg_absent; [[ $(reg_digest) == "$mg_old" ]]
echo R37C_MANAGEMENT_INSTALL_DENIED=PASS
[[ $(grep -c '^COMMIT;$' "$mgdir/management-storage.sql") == 1 && $(tail -1 "$mgdir/management-storage.sql") == COMMIT\; ]]
sed '$s/^COMMIT;$/ROLLBACK;/' "$mgdir/management-storage.sql" > "$work/management-rollback.sql"
[[ $(tail -1 "$work/management-rollback.sql") == ROLLBACK\; ]]
mg_approved -f "$work/management-rollback.sql" > "$work/management-install.log" 2>&1 || { echo R37C_MANAGEMENT_INSTALL_ROLLBACK_FAILED; tail -8 "$work/management-install.log"; exit 1; }
mg_absent; [[ $(reg_digest) == "$mg_old" ]]; echo R37C_MANAGEMENT_INSTALL_ROLLBACK=PASS
mg_approved -f "$mgdir/management-storage.sql" > "$work/management-install.log" 2>&1 || { echo R37C_MANAGEMENT_INSTALL_FAILED; tail -8 "$work/management-install.log"; exit 1; }
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN ('anon','authenticated','service_role','persona_r37c_key_storage_owner_v1') AND has_schema_privilege(oid,'persona_r37c_management','USAGE')) AND NOT has_table_privilege('persona_r37c_management_owner_v1','persona_r37c_keys.authorization_consumption','INSERT,UPDATE,DELETE,TRUNCATE') AND NOT has_column_privilege('persona_r37c_management_owner_v1','persona_r37c_keys.authorization_consumption','signed_bytes','SELECT') AND NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE member='persona_r37c_management_owner_v1'::regrole OR roleid='persona_r37c_management_owner_v1'::regrole)") == t ]]
echo R37C_MANAGEMENT_PRIVATE_ACL=PASS
# Choose the actual still-active key from the prior signed concurrency test, not a fabricated expected revocation target.
reg -At -c "SELECT jsonb_build_object('binding',to_jsonb(k),'consumed_ref',a.management_operation_id) FROM persona_r37c_keys.key_binding k JOIN persona_r37c_keys.authorization_consumption a ON a.authorization_id=k.enrollment_id WHERE k.deployment='isolated-registry-fixture' AND NOT EXISTS(SELECT 1 FROM persona_r37c_keys.binding_revocation r WHERE r.key_binding_id=k.key_binding_id)" > "$work/management-existing.json"
node - "$work/management-existing.json" <<'MG_TARGET'
const a=require('node:assert/strict'),fs=require('node:fs'),j=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));a(j.binding.deployment==='isolated-registry-fixture'&&j.consumed_ref&&j.binding.enrollment_evidence_sha256);
MG_TARGET
node "$mgdir/fixture.mjs" --emit "$work/management-fixture.sql" "$work/management-restart.sql" "$work/management-existing.json"
reg -At -f "$work/management-fixture.sql" > "$work/management-fixture.log" 2>&1 || { echo R37C_MANAGEMENT_FIXTURE_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/management-fixture.log" | tail -4 | cut -c1-220; exit 1; }
for m in R37C_MANAGEMENT_ALL_OPERATIONS=PASS R37C_MANAGEMENT_NEGATIVE=PASS; do grep -Fxq "$m" "$work/management-fixture.log"; echo "$m"; done
[[ $(reg_digest) == "$mg_old" && $(reg_old_rows) == "$oldrows" && $(reg_old_acl) == "$oldacl" ]]
echo R37C_MANAGEMENT_REGISTRY_UNCHANGED=PASS
# Extend only the disposable cluster after R2 owner regression passes.
phase=r37c_enrollment_tx
bridgedir="$stage/r37c/growth-applied-delivery-key-enrollment-tx-v1"
if reg -f "$bridgedir/enrollment-tx.sql" > "$work/bridge-denied.log" 2>&1; then echo R37C_ENROLLMENT_TX_UNAPPROVED_INSTALL_ACCEPTED; exit 1; fi
grep -Fq R37C_TX_INSTALL_DENIED "$work/bridge-denied.log"
[[ $(reg -At -c "SELECT to_regclass('persona_r37c_keys.authorization_tx_witness') IS NULL") == t ]]
echo R37C_ENROLLMENT_TX_INSTALL_DENIED=PASS
sed 's/^COMMIT;$/ROLLBACK;/' "$bridgedir/enrollment-tx.sql" > "$work/bridge-rollback.sql"
reg -c "SET personaos.r37c_enrollment_tx_install_approved='yes'" -f "$work/bridge-rollback.sql" > "$work/bridge-rollback.log" 2>&1 || { echo R37C_ENROLLMENT_TX_INSTALL_ROLLBACK_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/bridge-rollback.log" | tail -4 | cut -c1-240; exit 1; }
[[ $(reg -At -c "SELECT to_regclass('persona_r37c_keys.authorization_tx_witness') IS NULL AND to_regprocedure('persona_r37c_management.read_consumed_operation_v1(uuid,text,text,uuid,text)') IS NULL AND NOT has_column_privilege('persona_r37c_management_owner_v1','persona_r37c_keys.authorization_consumption','signed_sha256','SELECT')") == t ]]
echo R37C_ENROLLMENT_TX_INSTALL_ROLLBACK=PASS
reg -c "SET personaos.r37c_enrollment_tx_install_approved='yes'" -f "$bridgedir/enrollment-tx.sql" > "$work/bridge-install.log" 2>&1 || { echo R37C_ENROLLMENT_TX_INSTALL_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/bridge-install.log" | tail -4 | cut -c1-240; exit 1; }
[[ $(reg -At -c "SELECT NOT has_function_privilege('service_role','persona_r37c_keys.store_enrollment_with_tx_v1(uuid,bytea,bytea,bytea,bytea,text)','EXECUTE') AND NOT has_function_privilege('authenticated','persona_r37c_management.read_consumed_operation_v1(uuid,text,text,uuid,text)','EXECUTE') AND NOT has_column_privilege('persona_r37c_management_owner_v1','persona_r37c_keys.authorization_consumption','signed_bytes','SELECT') AND NOT has_table_privilege('persona_r37c_management_owner_v1','persona_r37c_keys.authorization_tx_witness','INSERT,UPDATE,DELETE,TRUNCATE') AND (SELECT relrowsecurity AND relforcerowsecurity FROM pg_class WHERE oid='persona_r37c_keys.authorization_tx_witness'::regclass)") == t ]]
echo R37C_ENROLLMENT_TX_PRIVATE_ACL=PASS
# Install only in disposable PG17 after owner bridge installation and before fixture memberships.
phase=r37c_enrollment_capability
capdir="$stage/r37c/growth-applied-delivery-key-enrollment-capability-v3"
if reg -f "$capdir/capability.sql" > "$work/cap-denied.log" 2>&1; then echo R37C_CAP_UNAPPROVED_INSTALL_ACCEPTED; exit 1; fi
grep -Fq R37C_CAP_INSTALL_DENIED "$work/cap-denied.log"
cap_absent(){ [[ $(reg -At -c "SELECT to_regrole('r37c_tls_observer_v1') IS NULL AND to_regprocedure('persona_r37c_management.observe_self_tls_v2()') IS NULL AND to_regrole('r37c_enroll_cap_v1') IS NULL AND to_regrole('r37c_revoke_cap_v1') IS NULL AND to_regprocedure('persona_r37c_keys.cap_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text)') IS NULL AND to_regprocedure('persona_r37c_management.cap_assert_v1(text)') IS NULL") == t ]]; }
cap_absent; echo R37C_CAP_INSTALL_DENIED=PASS
sed 's/^COMMIT;$/ROLLBACK;/' "$capdir/capability.sql" > "$work/cap-rollback.sql"
reg -c "SET personaos.r37c_enrollment_cap_install_approved='yes'" -f "$work/cap-rollback.sql" > "$work/cap-rollback.log" 2>&1 || { echo R37C_CAP_INSTALL_ROLLBACK_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/cap-rollback.log" | tail -4 | cut -c1-220; exit 1; }
cap_absent; echo R37C_CAP_INSTALL_ROLLBACK=PASS
reg -c "SET personaos.r37c_enrollment_cap_install_approved='yes'" -f "$capdir/capability.sql" > "$work/cap-install.log" 2>&1 || { echo R37C_CAP_INSTALL_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/cap-install.log" | tail -4 | cut -c1-220; exit 1; }
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid IN ('r37c_enroll_cap_v1'::regrole,'r37c_revoke_cap_v1'::regrole) OR member IN ('r37c_enroll_cap_v1'::regrole,'r37c_revoke_cap_v1'::regrole)) AND NOT has_function_privilege('service_role','persona_r37c_keys.cap_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text)','EXECUTE') AND NOT has_function_privilege('authenticated','persona_r37c_management.cap_pending_v1(text,uuid,text,text)','EXECUTE')") == t ]]
echo R37C_CAP_PRIVATE_ACL=PASS
# Real Node driver and TLS, only in this disposable cluster. The test login is not a runtime role.
pg_ctl -D "$work/db" -m fast -w stop
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' -keyout "$work/db/server.key" -out "$work/db/server.crt" >/dev/null 2>&1
chmod 600 "$work/db/server.key"; openssl rand -hex 24 > "$work/management-fixture-password"; chmod 600 "$work/management-fixture-password"
cat >> "$work/db/postgresql.conf" <<MGCONF
listen_addresses = '127.0.0.1'
ssl = on
ssl_cert_file = 'server.crt'
ssl_key_file = 'server.key'
MGCONF
cat > "$work/db/pg_hba.conf" <<'MGHBA'
local all postgres trust
hostssl r37c_registry_fixture r37c_management_fixture_login 127.0.0.1/32 scram-sha-256
hostssl r37c_registry_fixture r37c_cap_enroll_fixture,r37c_cap_revoke_fixture 127.0.0.1/32 scram-sha-256
MGHBA
pg_ctl -D "$work/db" -l "$work/registry-server.log" -w start
# Membership exists ONLY for the fixture connection and is revoked/dropped before final restart.
mgpw=$(cat "$work/management-fixture-password"); [[ $mgpw =~ ^[0-9a-f]{48}$ ]]
printf "CREATE ROLE r37c_management_fixture_login LOGIN NOINHERIT PASSWORD '%s';\nGRANT persona_r37c_management_owner_v1 TO r37c_management_fixture_login WITH INHERIT FALSE, SET TRUE;\n" "$mgpw" | reg >/dev/null
unset mgpw
node "$mgdir/tls-fixture.mjs" "$work" "$port" > "$work/management-tls.log" 2>&1 || { echo R37C_MANAGEMENT_TLS_FAILED; grep -E '^(AssertionError|Error:|code:)' "$work/management-tls.log" | head -5 | cut -c1-160; exit 1; }
for m in R37C_MANAGEMENT_TLS_CONCURRENT=PASS R37C_MANAGEMENT_TLS_TX_GUARD=PASS R37C_MANAGEMENT_TLS_STOP_ROLLBACK=PASS; do grep -Fxq "$m" "$work/management-tls.log"; echo "$m"; done
# Both owner memberships are disposable fixture-only, with no production runtime privilege.
reg -c 'GRANT persona_r37c_key_storage_owner_v1 TO r37c_management_fixture_login WITH INHERIT FALSE, SET TRUE;' >/dev/null
node "$bridgedir/bridge-fixture.mjs" "$work" "$port" > "$work/bridge-fixture.log" 2>&1 || { echo R37C_ENROLLMENT_TX_FIXTURE_FAILED; grep -E '^(AssertionError|Error:|code:)' "$work/bridge-fixture.log" | head -8 | cut -c1-220; exit 1; }
for m in R37C_ENROLLMENT_TX_ALL_ROLES=PASS R37C_ENROLLMENT_TX_HISTORICAL_DENIED=PASS R37C_ENROLLMENT_TX_STOP_ROLLBACK=PASS R37C_ENROLLMENT_TX_CROSS_TX_DENIED=PASS; do grep -Fxq "$m" "$work/bridge-fixture.log"; echo "$m"; done
# Dedicated fixture logins have precisely one non-owner capability each.
for k in enroll revoke; do
  openssl rand -hex 24 > "$work/cap-$k-password"; chmod 600 "$work/cap-$k-password"
  cap_pw=$(cat "$work/cap-$k-password"); [[ $cap_pw =~ ^[0-9a-f]{48}$ ]]
  printf "CREATE ROLE r37c_cap_%s_fixture LOGIN NOINHERIT PASSWORD '%s';\nGRANT r37c_%s_cap_v1 TO r37c_cap_%s_fixture WITH INHERIT FALSE, SET TRUE;\n" "$k" "$cap_pw" "$k" "$k" | reg >/dev/null
  unset cap_pw
done
node "$capdir/capability-fixture.mjs" "$work" "$port" > "$work/cap-fixture.log" 2>&1 || { echo R37C_CAP_FIXTURE_FAILED; grep -E '^(R37C_CAP_[A-Z_]+=PASS|R37C_CAP_DB_SQLSTATE=|R37C_CAP_DB_ACK=|R37C_CAP_UNEXPECTED_RESULT=|AssertionError|Error:|code:|[[:space:]]*actual:|[[:space:]]*expected:)' "$work/cap-fixture.log" | head -12 | cut -c1-220; exit 1; }
for m in R37C_CAP_TLS_OBSERVER_BOUNDARY=PASS R37C_CAP_DEFERRED_INVOKER_REPRO=PASS R37C_CAP_ROLE_BOUNDARIES=PASS R37C_CAP_SIGNED_SCOPE_DENIED=PASS R37C_CAP_ALL_ROLES=PASS R37C_CAP_HISTORICAL_DENIED=PASS R37C_CAP_STOP_ROLLBACK=PASS R37C_CAP_OWNER_LOGIN_DENIED=PASS; do grep -Fxq "$m" "$work/cap-fixture.log"; echo "$m"; done
for k in enroll revoke; do reg -c "REVOKE r37c_${k}_cap_v1 FROM r37c_cap_${k}_fixture; DROP ROLE r37c_cap_${k}_fixture;" >/dev/null; rm -f -- "$work/cap-$k-password"; done
[[ $(reg -At -c "SELECT to_regrole('r37c_cap_enroll_fixture') IS NULL AND to_regrole('r37c_cap_revoke_fixture') IS NULL AND NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid IN ('r37c_enroll_cap_v1'::regrole,'r37c_revoke_cap_v1'::regrole))") == t ]]
echo R37C_CAP_FIXTURE_LOGINS_REMOVED=PASS
reg -c 'REVOKE persona_r37c_key_storage_owner_v1 FROM r37c_management_fixture_login;' >/dev/null
reg -c 'REVOKE persona_r37c_management_owner_v1 FROM r37c_management_fixture_login; DROP ROLE r37c_management_fixture_login;' >/dev/null
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE member='persona_r37c_key_storage_owner_v1'::regrole OR roleid='persona_r37c_key_storage_owner_v1'::regrole)") == t ]]
rm -f -- "$work/management-fixture-password"
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE member='persona_r37c_management_owner_v1'::regrole OR roleid='persona_r37c_management_owner_v1'::regrole) AND to_regrole('r37c_management_fixture_login') IS NULL") == t ]]
echo R37C_MANAGEMENT_FIXTURE_LOGIN_REMOVED=PASS
mg_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_agg(to_jsonb(e) ORDER BY approval_id)::text,'UTF8')),'hex') FROM persona_r37c_management.management_evidence e"; }
mg_before=$(mg_digest); [[ $mg_before =~ ^[0-9a-f]{64}$ ]]
bridge_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_agg(to_jsonb(w) ORDER BY authorization_id)::text,'UTF8')),'hex') FROM persona_r37c_keys.authorization_tx_witness w"; }
bridge_before=$(bridge_digest); [[ $bridge_before =~ ^[0-9a-f]{64}$ ]]
before_reg=$(reg_digest); [[ $before_reg =~ ^[0-9a-f]{64}$ ]]
pg_ctl -D "$work/db" -m fast -w stop
pg_ctl -D "$work/db" -l "$work/registry-server.log" -w start
[[ $(reg_digest) == "$before_reg" && $(reg_old_rows) == "$oldrows" && $(reg_old_acl) == "$oldacl" ]]
echo R37C_REGISTRY_RESTART_EXACT=PASS
reg -At -f "$work/evidence-restart.sql" > "$work/evidence-restart.log" 2>&1 || { echo R37C_EVIDENCE_RESTART_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/evidence-restart.log" | tail -4 | cut -c1-220; exit 1; }
grep -Fxq R37C_EVIDENCE_RESTART_READBACK=PASS "$work/evidence-restart.log"; [[ $(reg_digest) == "$before_reg" ]]; echo R37C_EVIDENCE_RESTART_READBACK=PASS
reg -At -f "$work/management-restart.sql" > "$work/management-restart.log" 2>&1 || { echo R37C_MANAGEMENT_RESTART_FAILED; grep -E '^psql:.*(ERROR|FATAL):' "$work/management-restart.log" | tail -4 | cut -c1-220; exit 1; }
grep -Fxq R37C_MANAGEMENT_RESTART=PASS "$work/management-restart.log"; [[ $(mg_digest) == "$mg_before" ]]; echo R37C_MANAGEMENT_RESTART=PASS
[[ $(bridge_digest) == "$bridge_before" ]]; echo R37C_ENROLLMENT_TX_RESTART_EXACT=PASS
source "$stage/r37c/growth-applied-delivery-package-a-v2/run-a-fixture.sh"
pg_ctl -D "$work/db" -m fast -w stop
[[ ! -e $work/db/postmaster.pid && ! -e $work/db-r36/postmaster.pid ]]
rm -rf -- "$work/db"; mv -- "$work/db-r36" "$work/db"
echo R37C_REGISTRY_ISOLATED_CLUSTER_CLEANUP=PASS
