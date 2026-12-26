# Run only after frozen C R3 fixture cluster has stopped. No production access.
(
 set -Eeuo pipefail
 umask 077
 [[ -d "$work" && ! -L "$work" && ! -e "$work/db/postmaster.pid" && ! -e "$work/db-r36/postmaster.pid" ]]
 droot="$work/d-physical"; mkdir -m 700 "$droot"
 cleanup_d(){ local rc=$? k; trap - EXIT; set +e; for k in p c; do
  if [[ -f "$droot/$k/db/postmaster.pid" ]]; then
   [[ ! -L "$droot/$k/db" && $(sed -n '2p' "$droot/$k/db/postmaster.pid") == "$droot/$k/db" ]] && pg_ctl -D "$droot/$k/db" -m fast -w -t 30 stop >/dev/null 2>&1 || rc=1
  fi
 done
 if [[ -z $(find "$droot" -name postmaster.pid -print -quit) ]]; then rm -rf -- "$droot" || rc=1; else rc=1; fi
 if [[ $rc == 0 ]]; then echo R37D_PHYSICAL_CLUSTER_CLEANUP=PASS; fi; exit "$rc";
 }; trap cleanup_d EXIT; trap 'exit 143' TERM HUP; trap 'exit 130' INT
 phase=r37d_physical_transport_probe
 [[ $(awk '/MemAvailable:/{print $2}' /proc/meminfo) -ge 393216 ]] || { echo R37D_HOLD_MEMORY; exit 2; }
 dbsuper=$(id -un); [[ $dbsuper =~ ^[a-zA-Z_][a-zA-Z0-9_]*$ ]]
 pick_port(){ node -e 'const s=require("node:net").createServer();s.listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close()})'; }
 pp=$(pick_port); cp=$(pick_port); [[ $pp =~ ^[0-9]+$ && $cp =~ ^[0-9]+$ && $pp != "$cp" && $pp != "$port" && $cp != "$port" ]]
 dsql(){ local k=$1; shift; local pt=$pp; [[ $k == p ]] || pt=$cp; psql -X -w -q -v ON_ERROR_STOP=1 -h "$droot/$k/s" -p "$pt" -U "$dbsuper" "$@"; }
 for k in p c; do
  pt=$pp; db=r37c_registry_fixture; [[ $k == p ]] || { pt=$cp; db=r37c_a_civ_fixture; }
  mkdir -m 700 "$droot/$k" "$droot/$k/s"
  initdb -D "$droot/$k/db" -U "$dbsuper" --auth-local=trust --auth-host=scram-sha-256 --no-locale -E UTF8 > "$droot/$k/init.log" 2>&1
  openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' -keyout "$droot/$k/db/server.key" -out "$droot/$k/db/server.crt" >/dev/null 2>&1
  chmod 600 "$droot/$k/db/server.key"
  cat >> "$droot/$k/db/postgresql.conf" <<CONF
listen_addresses = '127.0.0.1'
unix_socket_directories = '$droot/$k/s'
unix_socket_permissions = 0700
port = $pt
ssl = on
ssl_cert_file = 'server.crt'
ssl_key_file = 'server.key'
shared_buffers = '8MB'
max_connections = 8
log_min_error_statement = panic
CONF
  printf 'local all %s trust\nhostssl %s r37d_%s_writer,r37d_%s_reader 127.0.0.1/32 scram-sha-256\n' "$dbsuper" "$db" "$k" "$k" > "$droot/$k/db/pg_hba.conf"
  pg_ctl -D "$droot/$k/db" -l "$droot/$k/server.log" -w -t 30 start >/dev/null
  dsql "$k" -d postgres -c "CREATE DATABASE $db" >/dev/null
  for role in writer reader; do openssl rand -hex 24 > "$droot/$k/$role-password"; pw=$(cat "$droot/$k/$role-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]; printf "CREATE ROLE r37d_%s_%s LOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD '%s';\n" "$k" "$role" "$pw" | dsql "$k" -d "$db" >/dev/null; unset pw; done
  dsql "$k" -d "$db" -c "REVOKE ALL ON DATABASE $db FROM PUBLIC; GRANT CONNECT ON DATABASE $db TO r37d_${k}_reader,r37d_${k}_writer; CREATE SCHEMA r37d_probe; REVOKE ALL ON SCHEMA r37d_probe FROM PUBLIC; CREATE TABLE r37d_probe.evidence(id uuid PRIMARY KEY,payload text NOT NULL); GRANT USAGE ON SCHEMA r37d_probe TO r37d_${k}_reader,r37d_${k}_writer; GRANT SELECT ON r37d_probe.evidence TO r37d_${k}_reader; GRANT INSERT ON r37d_probe.evidence TO r37d_${k}_writer;" >/dev/null
 done
 probe="$stage/r37c/growth-applied-delivery-package-d-physical-transport-v1/pg-transport-fixture.mjs"
 psqlpath=$(command -v psql); [[ -f "$psqlpath" && ! -L "$psqlpath" ]]
 identity(){ R37D_MODE=identity node "$probe" "$droot" "$pp" "$cp" "$psqlpath"; }
 identity > "$droot/before.json"
 echo R37D_PHYSICAL_CLUSTER_IDENTITY=PASS
 R37D_MODE=probe node "$probe" "$droot" "$pp" "$cp" "$psqlpath" > "$droot/probe.log" 2>&1 || { echo R37D_PG_PROBE_FAILED; grep -E '^(AssertionError|Error:|[[:space:]]*code:)' "$droot/probe.log" | head -6 | cut -c1-160; exit 1; }
 for m in R37D_PHYSICAL_TLS_ACL=PASS R37D_PG_COMMIT_RESPONSE_CUT_BOTH=PASS R37D_PG_COMMIT_REQUEST_CUT_BOTH=PASS R37D_PG_DUPLICATE_EVIDENCE_DENIED=PASS; do grep -Fxq "$m" "$droot/probe.log"; echo "$m"; done
 for k in p c; do db=r37c_registry_fixture; [[ $k == p ]] || db=r37c_a_civ_fixture; dsql "$k" -d "$db" -At -c 'SELECT id::text||chr(124)||payload FROM r37d_probe.evidence ORDER BY id' > "$droot/$k/before"; [[ $(wc -l < "$droot/$k/before") == 1 ]]; done
 for k in p c; do
  other=c; odb=r37c_a_civ_fixture; [[ $k == p ]] || { other=p; odb=r37c_registry_fixture; }
  otherstart=$(dsql "$other" -d "$odb" -At -c 'SELECT pg_postmaster_start_time()::text'); pg_ctl -D "$droot/$k/db" -m fast -w -t 30 stop >/dev/null
  [[ $(dsql "$other" -d "$odb" -At -c 'SELECT pg_postmaster_start_time()::text') == "$otherstart" ]]
  pg_ctl -D "$droot/$k/db" -l "$droot/$k/server.log" -w -t 30 start >/dev/null
  [[ $(dsql "$other" -d "$odb" -At -c 'SELECT pg_postmaster_start_time()::text') == "$otherstart" ]]
 done
 identity > "$droot/after.json"
 node --input-type=module - "$droot" <<'JS'
import assert from 'node:assert/strict';import {readFileSync} from 'node:fs';const r=process.argv[2],a=JSON.parse(readFileSync(r+'/before.json')),b=JSON.parse(readFileSync(r+'/after.json'));for(const k of ['persona','civilization']){assert.notEqual(a[k].postmaster_started,b[k].postmaster_started);const {postmaster_started:_,...x}=a[k],{postmaster_started:__,...y}=b[k];assert.deepEqual(x,y)}
JS
 for k in p c; do db=r37c_registry_fixture; [[ $k == p ]] || db=r37c_a_civ_fixture; dsql "$k" -d "$db" -At -c 'SELECT id::text||chr(124)||payload FROM r37d_probe.evidence ORDER BY id' > "$droot/$k/after"; cmp -s "$droot/$k/before" "$droot/$k/after"; done
 echo R37D_PHYSICAL_INDEPENDENT_RESTART_EXACT=PASS
)
