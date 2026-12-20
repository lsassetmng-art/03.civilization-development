# Sourced only in the original disposable PG17 runner before its TLS regressions.
# All copied bytes are the stopped disposable fixture, never R28/R33 or production.
phase=r37w_positive_clone
r37w_positive_clone(){
 local b="$work/r37w-base-db" h="$stage/r37w" base_bytes free_kib before after
 [[ $work == "$HOME/.tmp/d23b-r6."* && -d "$work/db" && ! -L "$work/db" && ! -e "$b" ]]
 [[ $(realpath "$work/db") == "$work/db" && $(psql_local -d postgres -At -c "SELECT current_setting('data_directory')||'|'||current_setting('server_version_num')||'|'||current_setting('listen_addresses')") == "$work/db|170011|127.0.0.1" ]]
 [[ -z $(find "$work/db" -type l -print -quit) ]]
 base_bytes=$(du -sk "$work/db" | awk '{print $1}'); free_kib=$(df -Pk "$work" | awk 'NR==2{print $4}'); [[ $base_bytes =~ ^[0-9]+$ && $free_kib =~ ^[0-9]+$ && $free_kib -gt $((base_bytes*2+65536)) ]]
 pg_ctl -D "$work/db" -m fast -w stop
 [[ ! -e "$work/db/postmaster.pid" ]]
 mv -- "$work/db" "$b"; cp -a -- "$b" "$work/db"
 (cd "$b"; find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$work/r37w-original.sha256"
 (cd "$work/db"; sha256sum --quiet -c "$work/r37w-original.sha256")
 pg_ctl -D "$work/db" -l "$work/server.log" -w start
 [[ $(psql_local -d postgres -At -c "SELECT current_setting('data_directory')||'|'||current_setting('server_version_num')") == "$work/db|170011" ]]
 # Exact owner-gated SQL, corrected R37P R2 writer. Test roles exist only in clone.
 psql_local -d postgres <<'R37W_ROLES'
CREATE ROLE r37b_sealed_review_writer_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE r37b_sealed_approval_writer_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE r37b_civ_sealed_review_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE r37b_civ_sealed_approval_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
R37W_ROLES
 psql_local -d persona_fixture -c 'SET ROLE persona_applied_delivery_storage_owner_v1' -c "SET persona_admin.applied_delivery_sealed_storage_install_approved='yes'" -f "$h/sealed-storage-migration.sql"
 psql_local -d persona_fixture -c 'SET ROLE persona_admin_storage_owner_v1' -c "SET persona_admin.sealed_authority_install_approved='yes'" -f "$h/persona-sealed-authority.sql"
 psql_local -d postgres -c 'SET ROLE civilization_auth_owner' -c "SET civilization.sealed_authority_install_approved='yes'" -f "$h/civ-sealed-authority.sql"
 psql_local -d persona_fixture -c 'SET ROLE persona_applied_delivery_storage_owner_v1' -c "SET persona_admin.sealed_write_install_approved='yes'" -f "$h/sealed-write.sql"
 local pw pair login role; pw=$(cat "$work/fixture-password"); [[ $pw =~ ^[a-f0-9]{48}$ ]]
 { for pair in 'r37p_fixture_review:r37b_sealed_review_writer_v1' 'r37p_fixture_approval:r37b_sealed_approval_writer_v1' 'r37p_fixture_civ_review:r37b_civ_sealed_review_v1' 'r37p_fixture_civ_approval:r37b_civ_sealed_approval_v1'; do login=${pair%:*}; role=${pair#*:}; printf "CREATE ROLE %s LOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS PASSWORD '%s';\nGRANT %s TO %s WITH INHERIT FALSE, SET TRUE;\n" "$login" "$pw" "$role" "$login"; done; } | psql_local -d postgres
 unset pw
 cat >> "$work/db/pg_hba.conf" <<'R37W_HBA'
hostssl persona_fixture r37p_fixture_review,r37p_fixture_approval 127.0.0.1/32 scram-sha-256
hostssl postgres r37p_fixture_civ_review,r37p_fixture_civ_approval 127.0.0.1/32 scram-sha-256
R37W_HBA
 pg_ctl -D "$work/db" reload
 node "$stage/r37w-verify-positive.mjs" "$work" "$port" | tee "$work/r37w-results.txt"
 grep -Fxq R37W_POSITIVE_TLS_PASS=4 "$work/r37w-results.txt"
 grep -Fxq R37W_APPOINTMENTS_ACTIVE=PASS "$work/r37w-results.txt"
 r37w_digest(){ psql_local -d persona_fixture -At -c "SET timezone='UTC'; SELECT CASE WHEN (SELECT count(*) FROM persona_applied_delivery_admin.applied_delivery_review_v1)=1 AND (SELECT count(*) FROM persona_applied_delivery_admin.applied_delivery_approval_v1)=1 THEN encode(sha256(convert_to(jsonb_build_array((SELECT jsonb_agg(to_jsonb(t) ORDER BY review_id) FROM persona_applied_delivery_admin.applied_delivery_review_v1 t),(SELECT jsonb_agg(to_jsonb(t) ORDER BY approval_id) FROM persona_applied_delivery_admin.applied_delivery_approval_v1 t))::text,'UTF8')),'hex') ELSE 'INVALID' END;"; }
 before=$(r37w_digest); [[ $before =~ ^[a-f0-9]{64}$ ]]
 pg_ctl -D "$work/db" -m fast -w stop; pg_ctl -D "$work/db" -l "$work/server.log" -w start
 after=$(r37w_digest); [[ $before == "$after" ]]; echo R37W_POSITIVE_RESTART_EXACT=PASS
 pg_ctl -D "$work/db" -m fast -w stop; [[ ! -e "$work/db/postmaster.pid" ]]
 (cd "$b"; find . -type f -print0 | sort -z | xargs -0 sha256sum) > "$work/r37w-original-after.sha256"
 cmp -s "$work/r37w-original.sha256" "$work/r37w-original-after.sha256"
 rm -rf -- "$work/db"; mv -- "$b" "$work/db"
 [[ ! -e "$b" ]]; pg_ctl -D "$work/db" -l "$work/server.log" -w start
 [[ $(psql_local -d persona_fixture -At -c "SELECT (SELECT count(*) FROM persona_applied_delivery_admin.applied_delivery_review_v1)||'|'||(SELECT count(*) FROM persona_applied_delivery_admin.applied_delivery_approval_v1)||'|'||(SELECT count(*) FROM persona_admin.appointment_event WHERE role_code IN ('applied_delivery_reviewer','applied_delivery_resolution_admin'))") == '0|0|0' ]]
 [[ $(psql_local -d postgres -At -c "SELECT count(*) FROM pg_roles WHERE rolname IN ('r37p_fixture_review','r37p_fixture_approval','r37p_fixture_civ_review','r37p_fixture_civ_approval','r37b_sealed_review_writer_v1','r37b_sealed_approval_writer_v1','r37b_civ_sealed_review_v1','r37b_civ_sealed_approval_v1')") == 0 ]]
 echo R37W_ORIGINAL_FIXTURE_RESTORED=PASS
}
r37w_positive_clone
