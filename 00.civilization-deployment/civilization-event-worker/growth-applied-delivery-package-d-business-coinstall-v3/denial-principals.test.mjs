import {test} from 'node:test';import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';import {createHash} from 'node:crypto';import {spawnSync} from 'node:child_process';import {fileURLToPath} from 'node:url';
const read=n=>readFileSync(new URL(n,import.meta.url),'utf8');const sql=read('./denial-principals.sql'),check=read('./denial-principals-check.sql'),shell=read('./run-denial-principals.sh');
const frozen=read('../../stage/growth-applied-delivery-package-c-recovery-reader-v1/civilization-recovery-reader.sql');const baseline=read('../../stage/growth-applied-delivery-key-registry-storage-v1/fixture-baseline.sql');const sha=s=>createHash('sha256').update(s).digest('hex');
test('frozen recovery SQL hash and all three REVOKE targets',()=>{assert.equal(sha(frozen),'75495a74f0fa1cf31244652c2785f045717ea75bffa40945bc2a46bc712b66a0');assert.match(frozen,/REVOKE ALL ON FUNCTION civilization_r37c_delivery\.c_recovery_receipt_v1\(jsonb\) FROM PUBLIC,anon,authenticated,service_role;/)});
test('source fixture roles unchanged, BYPASSRLS only source service_role',()=>{assert.equal(sha(baseline),'a87994985ff4bd003610bae4c5adf5dc5b563ee47abdee129e8ae7c8c817eaa2');assert.match(baseline,/CREATE ROLE service_role NOLOGIN NOINHERIT BYPASSRLS;/)});
for(const name of ['anon','authenticated','service_role'])test('deny-only role '+name,()=>assert.ok(sql.includes(`CREATE ROLE ${name} NOLOGIN NOINHERIT NOSUPERUSER NOCREATEROLE NOCREATEDB NOREPLICATION NOBYPASSRLS CONNECTION LIMIT -1;`)));
test('no additional role, grant or role mutation',()=>{assert.equal([...sql.matchAll(/^CREATE ROLE /gm)].length,3);assert.doesNotMatch(sql,/^\s*(GRANT|ALTER ROLE|DROP ROLE|REVOKE)\b/im);assert.doesNotMatch(sql,/\bPASSWORD\s+['"]/i)});
test('transaction, exact isolated identity, explicit gate and no existing role',()=>{assert.equal(sql.match(/^BEGIN;$/gm).length,1);assert.equal(sql.match(/^COMMIT;$/gm).length,1);for(const s of ['r37c_a_civ_fixture','d-business/civilization/db','170011','inet_server_addr() IS NOT NULL','fixture_approved','IS DISTINCT FROM \'yes\'','to_regnamespace(\'persona_r37c_keys\') IS NOT NULL','OR EXISTS(SELECT 1 FROM pg_roles'])assert.ok(sql.includes(s),s)});
test('catalog check covers attributes, password, membership, dependencies and role config',()=>{for(const s of ['count(*)=3','NOT r.rolcanlogin','NOT r.rolinherit','NOT r.rolsuper','NOT r.rolcreaterole','NOT r.rolcreatedb','NOT r.rolreplication','NOT r.rolbypassrls','r.rolpassword IS NULL','r.rolvaliduntil IS NULL','m.roleid=r.oid OR m.member=r.oid OR m.grantor=r.oid','s.setrole=r.oid','d.refobjid=r.oid'])assert.ok(check.includes(s),s)});
test('actual install route is Civ only; reuse unapproved and rollback helper',()=>{assert.match(shell,/a_install a_civ .*denial-principals\.sql/);assert.doesNotMatch(shell,/a_install reg|reg -f|reg -c /);assert.match(shell,/d_check_cluster persona; d_check_cluster civilization/)});
test('post restart confirms Persona digest and lack of schema/function access',()=>{assert.match(shell,/d_persona_auth_role_digest\) == "\$d_persona_auth_before"/);assert.match(shell,/NOT has_function_privilege/);assert.match(shell,/NOT has_schema_privilege/);assert.match(shell,/SELECT v\.rolconfig FROM pg_roles v WHERE v\.oid=r\.oid/);assert.doesNotMatch(check,/r\.rolconfig/)});
// Exercise the actual shell orchestration with deterministic fake psql responses; not a DB test.
const path=fileURLToPath(new URL('./run-denial-principals.sh',import.meta.url));
function run(mode='ok'){const script=`set -euo pipefail
stage=/test; oldid=123; mode=$1; file=$2
calls=0
# subprocesses do not mutate parent state; flags are based on query and scenario.
d_check_cluster(){ [[ $mode != cluster_bad ]]; }
reg(){ case "$*" in *system_identifier*) echo 123;; *'count(*)=3'*) [[ $mode != source_bad ]] && echo t || echo f;; *jsonb_agg*) printf '%064d\\n' 1;; *) exit 99;; esac; }
a_civ(){ case "$*" in *system_identifier*) echo 456;; *denial-principals-check.sql*) [[ $mode != catalog_bad ]] && echo t || echo f;; *has_function_privilege*) [[ $mode != post_acl_bad ]] && echo t || echo f;; *) exit 98;; esac; }
a_install(){ [[ $1 == a_civ && $mode != install_bad ]] || return 2; echo INSTALL_OK; }
source "$file"
d_verify_denial_principals
`;return spawnSync('bash',['-c',script,'test',mode,path],{encoding:'utf8'})}
test('shell success requires both markers',()=>{const r=run();assert.equal(r.status,0,r.stderr);assert.match(r.stdout,/R37D_BUSINESS_DENIAL_PRINCIPALS=PASS/);assert.match(r.stdout,/R37D_BUSINESS_DENIAL_PRINCIPALS_AFTER_RESTART=PASS/)});
for(const mode of ['cluster_bad','source_bad','install_bad','catalog_bad','post_acl_bad'])test('shell holds '+mode,()=>{const r=run(mode);assert.notEqual(r.status,0,r.stdout);assert.doesNotMatch(r.stdout,/R37D_BUSINESS_DENIAL_PRINCIPALS_AFTER_RESTART=PASS/)});
