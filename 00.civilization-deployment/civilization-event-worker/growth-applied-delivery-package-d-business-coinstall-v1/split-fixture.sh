# Sourced only after A/B have completed in the hash-pinned isolated registry runner.
# Keep Persona's cluster identifier and full XID history; restore only Civ fixture.
phase=r37d_business_split
[[ $work == "$HOME/.tmp/d23b-r6."* && -d $work && ! -L $work && $(realpath -e "$work") == "$work" ]]
[[ -d $work/db && ! -L $work/db && -d $work/db-r36 && ! -e $work/db-r36/postmaster.pid && ! -e $work/d-business ]]
[[ $(reg -At -c "SELECT current_database()||'|'||current_setting('data_directory')||'|'||current_setting('server_version_num')||'|'||(inet_server_addr() IS NULL)::text") == "r37c_registry_fixture|$work/db|170011|true" ]]
[[ $(a_civ -At -c "SELECT current_database()||'|'||current_setting('data_directory')||'|'||current_setting('server_version_num')||'|'||(inet_server_addr() IS NULL)::text") == "r37c_a_civ_fixture|$work/db|170011|true" ]]
[[ $(b_digest) == "$b_before_restart" ]] || { echo R37D_HOLD_PRIOR_HISTORY; return 2; }
d_a_before=$(a_digest); [[ $d_a_before =~ ^[0-9a-f]{64}$ ]]
# Only the pinned runtime wrappers may supply dump tools; no RPM install/fallback.
for t in pg_dump pg_restore; do
 [[ $(command -v "$t") == "$HOME/pgbin/$t" && -f $HOME/pgbin/$t && ! -L $HOME/pgbin/$t && $("$t" --version) == "$t (PostgreSQL) 17.11" ]] || { echo "R37D_HOLD_PRIVATE_TOOL_$t"; return 2; }
done
[[ $(awk '/MemAvailable:/{print $2}' /proc/meminfo) -ge 393216 ]]
[[ $(df -Pk "$work" | awk 'END{print $4}') -ge 1048576 ]]
# This fixture transfer is not a production migration. Refuse cluster-local XID columns,
# foreign tables, custom tablespaces, DB/role settings, unexpected roles or other DBs.
[[ $(a_civ -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_attribute a JOIN pg_class c ON c.oid=a.attrelid JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname NOT IN('pg_catalog','information_schema') AND n.nspname NOT LIKE 'pg_%' AND a.attnum>0 AND NOT a.attisdropped AND (a.atttypid IN('xid'::regtype,'xid8'::regtype) OR a.attname ~ '(^|_)(xid|txid|transaction_id|backend_pid)($|_)')) AND NOT EXISTS(SELECT 1 FROM pg_foreign_table) AND NOT EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname NOT LIKE 'pg_%' AND c.reltablespace<>0) AND NOT EXISTS(SELECT 1 FROM pg_db_role_setting WHERE setdatabase=(SELECT oid FROM pg_database WHERE datname=current_database()))") == t ]]
[[ $(reg -At -c "SELECT count(*)=2 AND bool_and(datname IN('r37c_registry_fixture','r37c_a_civ_fixture')) FROM pg_database WHERE datname NOT IN('postgres','template0','template1')") == t ]]
[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolcanlogin AND rolname<>'postgres') AND NOT EXISTS(SELECT 1 FROM pg_stat_activity WHERE backend_type='client backend' AND pid<>pg_backend_pid())") == t ]]
roles="'civilization_auth_owner','civilization_auth_runtime','r37c_a_civ_reader_v1','r37c_a_civ_tls_observer_v1','r37c_b_civ_reader_v1'"
[[ $(a_civ -At -c "SELECT count(*)=5 AND bool_and(NOT rolcanlogin AND NOT rolsuper AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication AND NOT rolbypassrls AND rolconnlimit=-1 AND rolvaliduntil IS NULL AND rolconfig IS NULL) FROM pg_roles WHERE rolname IN($roles)") == t ]]
[[ $(a_civ -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_shdepend d JOIN pg_roles r ON r.oid=d.refobjid WHERE d.refclassid='pg_authid'::regclass AND (d.dbid=(SELECT oid FROM pg_database WHERE datname=current_database()) OR (d.dbid=0 AND d.classid='pg_database'::regclass AND d.objid=(SELECT oid FROM pg_database WHERE datname=current_database()))) AND r.rolname NOT IN('postgres',$roles))") == t ]]
[[ $(a_civ -At -c "SELECT count(*)=1 AND bool_and(r.rolname='pg_read_all_stats' AND m.rolname='r37c_a_civ_tls_observer_v1' AND a.inherit_option AND NOT a.set_option AND NOT a.admin_option AND g.rolname='postgres') FROM pg_auth_members a JOIN pg_roles r ON r.oid=a.roleid JOIN pg_roles m ON m.oid=a.member JOIN pg_roles g ON g.oid=a.grantor WHERE r.rolname IN($roles) OR m.rolname IN($roles)") == t ]]
droot="$work/d-business"; mkdir -m 700 "$droot" "$droot/persona" "$droot/persona/s" "$droot/civilization" "$droot/civilization/s" "$droot/auth"
d_persona_port=$port
d_civilization_port=$(node -e 'const s=require("node:net").createServer();s.listen(0,"127.0.0.1",()=>{console.log(s.address().port);s.close()})')
[[ $d_persona_port =~ ^[0-9]+$ && $d_civilization_port =~ ^[0-9]+$ && $d_persona_port != "$d_civilization_port" ]]
oldid=$(reg -At -c 'SELECT (pg_control_system()).system_identifier::text'); [[ $oldid =~ ^[1-9][0-9]+$ ]]
# Generate only exact no-login role declarations, never credentials.
a_civ -At -c "SELECT format('CREATE ROLE %I NOLOGIN %s NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;',rolname,CASE WHEN rolinherit THEN 'INHERIT' ELSE 'NOINHERIT' END) FROM pg_roles WHERE rolname IN($roles) ORDER BY rolname" > "$droot/roles.sql"
[[ $(wc -l < "$droot/roles.sql") == 5 ]]
printf '%s\n' 'GRANT pg_read_all_stats TO r37c_a_civ_tls_observer_v1 WITH INHERIT TRUE, SET FALSE, ADMIN FALSE;' >> "$droot/roles.sql"
# Fixture row digest: stable logical content independent of physical tuple order.
# The only non-system namespace permitted in this source is civilization_auth (+ public).
[[ $(a_civ -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_namespace WHERE nspname NOT IN('pg_catalog','information_schema','public','civilization_auth') AND nspname NOT LIKE 'pg_%')") == t ]]
d_civ_rows(){ local fn=$1; "$fn" -At -c "SELECT format('SELECT %L||chr(124)||count(*)||chr(124)||encode(sha256(convert_to(coalesce(string_agg(to_jsonb(t)::text,chr(10) ORDER BY to_jsonb(t)::text COLLATE \"C\"),''''),''UTF8'')),''hex'') FROM %I.%I t;',n.nspname||'.'||c.relname,n.nspname,c.relname) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('civilization_auth','public') AND c.relkind IN('r','p','m') ORDER BY n.nspname,c.relname" | "$fn" -At; }
d_civ_rows a_civ > "$droot/source.rows"; [[ -s $droot/source.rows ]]
d_civ_sequences(){ local fn=$1; "$fn" -At -c "SELECT format('SELECT %L||chr(124)||last_value||chr(124)||is_called FROM %I.%I;',n.nspname||'.'||c.relname,n.nspname,c.relname) FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('civilization_auth','public') AND c.relkind='S' ORDER BY n.nspname,c.relname" | "$fn" -At; }
d_civ_meta(){ a_civ -At -c "SELECT jsonb_build_array(datname,pg_get_userbyid(datdba),encoding,datlocprovider,datistemplate,datallowconn,datconnlimit,datcollate,datctype,datlocale,datcollversion,datacl::text)::text FROM pg_database WHERE datname=current_database()"; }
d_civ_sequences a_civ > "$droot/source.sequences"; d_civ_meta > "$droot/source.meta"; [[ -s $droot/source.meta ]]
pg_dump -w -h "$work/s" -p "$port" -U postgres -d r37c_a_civ_fixture -Fc --create -f "$droot/civ.dump" 2>"$droot/dump.log"
[[ -s $droot/civ.dump && $(stat -c %s "$droot/civ.dump") -le 33554432 ]]
pg_dump -w -h "$work/s" -p "$port" -U postgres -d r37c_a_civ_fixture --schema-only > "$droot/source.schema" 2>>"$droot/dump.log"
# Stop source before moving Persona; never start a copied cluster with its original identity.
pg_ctl -D "$work/db" -m fast -w -t 30 stop >/dev/null
[[ ! -e $work/db/postmaster.pid ]]
mv -- "$work/db" "$droot/persona/db"
# New independent server and Auth certificates. No old private key is reused.
initdb -D "$droot/civilization/db" -U postgres --auth-local=trust --auth-host=scram-sha-256 --no-locale -E UTF8 > "$droot/init.log" 2>&1
for side in persona civilization auth; do
 certdir="$droot/$side"; [[ $side == auth ]] || certdir="$certdir/db"
 openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost -addext 'subjectAltName=DNS:localhost,IP:127.0.0.1' -keyout "$certdir/server.key" -out "$certdir/server.crt" >/dev/null 2>&1
 chmod 600 "$certdir/server.key"
done
for side in persona civilization; do
 pt=$d_persona_port; [[ $side == persona ]] || pt=$d_civilization_port
 cat >> "$droot/$side/db/postgresql.conf" <<CONF
listen_addresses = '127.0.0.1'
unix_socket_directories = '$droot/$side/s'
unix_socket_permissions = 0700
port = $pt
ssl = on
ssl_cert_file = 'server.crt'
ssl_key_file = 'server.key'
shared_buffers = '8MB'
max_connections = 12
log_min_error_statement = panic
CONF
 printf '%s\n' 'local all postgres trust' > "$droot/$side/db/pg_hba.conf"
 pg_ctl -D "$droot/$side/db" -l "$droot/$side/server.log" -w -t 30 start >/dev/null
done
reg(){ psql -X -w -q -v ON_ERROR_STOP=1 -h "$droot/persona/s" -p "$d_persona_port" -U postgres -d r37c_registry_fixture "$@"; }
a_civ(){ psql -X -w -q -v ON_ERROR_STOP=1 -h "$droot/civilization/s" -p "$d_civilization_port" -U postgres -d r37c_a_civ_fixture "$@"; }
d_civ_admin(){ psql -X -w -q -v ON_ERROR_STOP=1 -h "$droot/civilization/s" -p "$d_civilization_port" -U postgres -d postgres "$@"; }
d_persona_admin(){ psql -X -w -q -v ON_ERROR_STOP=1 -h "$droot/persona/s" -p "$d_persona_port" -U postgres -d postgres "$@"; }
d_civ_admin -f "$droot/roles.sql" >/dev/null
pg_restore -w -h "$droot/civilization/s" -p "$d_civilization_port" -U postgres -d postgres --create --exit-on-error "$droot/civ.dump" > "$droot/restore.log" 2>&1 || { echo R37D_CIV_RESTORE_FAILED; grep -E '^pg_restore: error:' "$droot/restore.log" | tail -5 | cut -c1-200; return 2; }
source "$stage/r37c/growth-applied-delivery-package-d-business-routing-v1/shell-routes.sh"
d_check_cluster persona; d_check_cluster civilization
[[ $(reg -At -c 'SELECT (pg_control_system()).system_identifier::text') == "$oldid" && $(a_civ -At -c 'SELECT (pg_control_system()).system_identifier::text') != "$oldid" ]]
[[ $(b_digest) == "$b_before_restart" && $(a_digest) == "$d_a_before" ]]
pg_dump -w -h "$droot/civilization/s" -p "$d_civilization_port" -U postgres -d r37c_a_civ_fixture --schema-only > "$droot/target.schema" 2>>"$droot/dump.log"
node "$stage/r37c/growth-applied-delivery-package-d-business-coinstall-v1/schema-compare.mjs" "$droot/source.schema" "$droot/target.schema"
d_civ_rows a_civ > "$droot/target.rows"; cmp -s "$droot/source.rows" "$droot/target.rows"
d_civ_sequences a_civ > "$droot/target.sequences"; cmp -s "$droot/source.sequences" "$droot/target.sequences"
d_civ_meta > "$droot/target.meta"; cmp -s "$droot/source.meta" "$droot/target.meta"
# Only now remove the duplicate disposable Civ DB and its five roles in Persona.
d_persona_admin -c 'DROP DATABASE r37c_a_civ_fixture' >/dev/null
d_persona_admin -c 'DROP ROLE civilization_auth_owner,civilization_auth_runtime,r37c_a_civ_reader_v1,r37c_a_civ_tls_observer_v1,r37c_b_civ_reader_v1' >/dev/null
[[ $(reg -At -c "SELECT to_regnamespace('civilization_auth') IS NULL AND NOT EXISTS(SELECT 1 FROM pg_database WHERE datname='r37c_a_civ_fixture') AND NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN($roles))") == t ]]
[[ $(a_civ -At -c "SELECT to_regnamespace('persona_r37c_keys') IS NULL AND NOT EXISTS(SELECT 1 FROM pg_database WHERE datname='r37c_registry_fixture') AND to_regrole('persona_r37c_key_storage_owner_v1') IS NULL") == t ]]
[[ $(b_digest) == "$b_before_restart" && $(a_digest) == "$d_a_before" ]]
rm -f -- "$droot/civ.dump" "$droot/roles.sql" "$droot/source.schema" "$droot/target.schema" "$droot/source.rows" "$droot/target.rows" "$droot/source.sequences" "$droot/target.sequences" "$droot/source.meta" "$droot/target.meta"
echo R37D_BUSINESS_SPLIT_HISTORY=PASS
