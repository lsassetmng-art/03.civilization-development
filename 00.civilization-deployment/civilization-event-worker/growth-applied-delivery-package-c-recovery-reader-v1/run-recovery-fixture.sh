# Sourced AFTER C R2 successful owner fixture, while its isolated cluster still exists.
phase=r37c_package_c_recovery_reader
rr="$stage/r37c/growth-applied-delivery-package-c-recovery-reader-v1"
[[ $(reg -At -c "SELECT current_database()||'|'||current_setting('data_directory')||'|'||current_setting('server_version_num')||'|'||(inet_server_addr() IS NULL)::text") == "r37c_registry_fixture|$work/db|170011|true" ]]
pre_p=$(c_p_digest); pre_c=$(c_c_digest)
a_install reg "$rr/persona-recovery-reader.sql" persona.r37c_c_recovery_reader_install_approved "SELECT to_regrole('r37c_c_persona_recovery_reader_v1') IS NULL AND to_regprocedure('persona_r37c_delivery.c_recovery_receipt_v1(jsonb)') IS NULL" R37C_C_RECOVERY_INSTALL_DENIED
a_install a_civ "$rr/civilization-recovery-reader.sql" civilization.r37c_c_recovery_reader_install_approved "SELECT to_regrole('r37c_c_civ_recovery_reader_v1') IS NULL AND to_regprocedure('civilization_r37c_delivery.c_recovery_receipt_v1(jsonb)') IS NULL" R37C_C_RECOVERY_INSTALL_DENIED
echo R37C_C_RECOVERY_INSTALL_GATES_ROLLBACK=PASS
cat >> "$work/db/pg_hba.conf" <<'RECOVERY_HBA'
hostssl r37c_registry_fixture r37c_c_fixture_p_read 127.0.0.1/32 scram-sha-256
hostssl r37c_a_civ_fixture r37c_c_fixture_c_read 127.0.0.1/32 scram-sha-256
RECOVERY_HBA
pg_ctl -D "$work/db" reload >/dev/null
for side in persona civilization; do
 openssl rand -hex 24 > "$work/c-recovery-$side-password"; chmod 600 "$work/c-recovery-$side-password"
 pw=$(cat "$work/c-recovery-$side-password"); [[ $pw =~ ^[0-9a-f]{48}$ ]]
 if [[ $side == persona ]]; then login=r37c_c_fixture_p_read; cap=r37c_c_persona_recovery_reader_v1; else login=r37c_c_fixture_c_read; cap=r37c_c_civ_recovery_reader_v1; fi
 printf "CREATE ROLE %s LOGIN NOINHERIT PASSWORD '%s';\nGRANT %s TO %s WITH INHERIT FALSE, SET TRUE, ADMIN FALSE;\n" "$login" "$pw" "$cap" "$login" | reg >/dev/null
 unset pw
done
node "$rr/recovery-fixture.mjs" "$work" "$port" > "$work/c-recovery-fixture.log" 2>&1 || { echo R37C_C_RECOVERY_FIXTURE_FAILED; grep -E '^(R37C_C_RECOVERY_[A-Z_0-9]+=(PASS|.*FAILURE)|R37C_C_RECOVERY_FAILURE_PHASE=|[Ee]rror:|AssertionError)' "$work/c-recovery-fixture.log" | tail -12 | cut -c1-240; exit 1; }
for m in R37C_C_RECOVERY_TLS_EXACT_12=PASS R37C_C_RECOVERY_CONFLICT_NO_RETRY=PASS R37C_C_RECOVERY_TLS_ACL=PASS R37C_C_RECOVERY_PLAINTEXT_DENIED=PASS R37C_C_RECOVERY_READ_ONLY_FIXTURE=PASS; do grep -Fxq "$m" "$work/c-recovery-fixture.log"; echo "$m"; done
pg_ctl -D "$work/db" -m fast -w stop
pg_ctl -D "$work/db" -l "$work/registry-server.log" -w start
node "$rr/recovery-fixture.mjs" "$work" "$port" > "$work/c-recovery-restart.log" 2>&1 || { echo R37C_C_RECOVERY_RESTART_FAILED; grep -E '^(R37C_C_RECOVERY_FAILURE_PHASE=|[Ee]rror:|AssertionError)' "$work/c-recovery-restart.log" | tail -6 | cut -c1-240; exit 1; }
grep -Fxq R37C_C_RECOVERY_READ_ONLY_FIXTURE=PASS "$work/c-recovery-restart.log"
echo R37C_C_RECOVERY_RESTART_EXACT=PASS
reg -c 'REVOKE r37c_c_persona_recovery_reader_v1 FROM r37c_c_fixture_p_read; REVOKE r37c_c_civ_recovery_reader_v1 FROM r37c_c_fixture_c_read; DROP ROLE r37c_c_fixture_p_read,r37c_c_fixture_c_read;' >/dev/null
rm -f -- "$work/c-recovery-persona-password" "$work/c-recovery-civilization-password"
[[ $(reg -At -c "SELECT to_regrole('r37c_c_fixture_p_read') IS NULL AND to_regrole('r37c_c_fixture_c_read') IS NULL") == t ]]
echo R37C_C_RECOVERY_FIXTURE_LOGINS_REMOVED=PASS
[[ $(c_p_digest) == "$pre_p" && $(c_c_digest) == "$pre_c" && $(c_sealed_digest) == "$c_prior" && $(b_digest) == "$b_before_restart" ]]
echo R37C_C_RECOVERY_HISTORY_UNCHANGED=PASS
