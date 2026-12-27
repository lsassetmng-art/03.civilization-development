# Source only after independent-cluster provisioning and before the derived C scripts.
# This file does not start a DB or execute SQL when sourced.
d_side_db(){ local side=${1:?}; shift; case "$side" in persona) reg "$@";; civilization) a_civ "$@";; *) return 2;; esac; }
d_dedicated_db(){ local role=${1:?}; shift; case "$role" in issuer|dispatch) reg "$@";; peer|relay) a_civ "$@";; *) return 2;; esac; }
d_live_db(){ local role=${1:?}; shift; case "$role" in issuer|enroll|prepare|execute) reg "$@";; civ|appointment_civ) a_civ "$@";; *) return 2;; esac; }
d_check_cluster(){ local side=${1:?} path="" db="" pt="" expected="" actual=""; case "$side" in persona) db=r37c_registry_fixture; pt=$d_persona_port;; civilization) db=r37c_a_civ_fixture; pt=$d_civilization_port;; *) return 2;; esac
 [[ $work == /* && $work != / && $pt =~ ^[0-9]+$ && $d_persona_port != "$d_civilization_port" ]] || return 2
 path="$work/d-business/$side/db"; [[ -d "$path" && ! -L "$path" && $(realpath "$path") == "$path" && -f "$path/postmaster.pid" && ! -L "$path/postmaster.pid" && $(sed -n '2p' "$path/postmaster.pid") == "$path" ]] || return 2
 expected="$db|$path|$pt|170011|true"; actual=$(d_side_db "$side" -At -c "SELECT current_database()||'|'||current_setting('data_directory')||'|'||current_setting('port')||'|'||current_setting('server_version_num')||'|'||(inet_server_addr() IS NULL)::text") || return 2
 [[ $actual == "$expected" ]]
}
d_reload_both(){ d_check_cluster persona && d_check_cluster civilization || return 2; pg_ctl -D "$work/d-business/persona/db" reload >/dev/null && pg_ctl -D "$work/d-business/civilization/db" reload >/dev/null; }
d_restart_independent(){ local side other start prior ids after; d_check_cluster persona && d_check_cluster civilization || return 2
 ids=$(reg -At -c 'SELECT (pg_control_system()).system_identifier::text') || return 2; after=$(a_civ -At -c 'SELECT (pg_control_system()).system_identifier::text') || return 2; [[ $ids =~ ^[1-9][0-9]+$ && $after =~ ^[1-9][0-9]+$ && $ids != "$after" ]] || return 2
 for side in persona civilization; do
  other=persona; [[ $side == persona ]] && other=civilization
  start=$(d_side_db "$other" -At -c 'SELECT pg_postmaster_start_time()::text') || return 2
  prior=$(d_side_db "$side" -At -c 'SELECT pg_postmaster_start_time()::text') || return 2
  [[ -n $start && -n $prior ]] || return 2
  pg_ctl -D "$work/d-business/$side/db" -m fast -w -t 30 stop || return 2
  [[ $(d_side_db "$other" -At -c 'SELECT pg_postmaster_start_time()::text') == "$start" ]] || return 2
  pg_ctl -D "$work/d-business/$side/db" -l "$work/d-business/$side/server.log" -w -t 30 start || return 2
  d_check_cluster "$side" || return 2
  [[ $(d_side_db "$other" -At -c 'SELECT pg_postmaster_start_time()::text') == "$start" && $(d_side_db "$side" -At -c 'SELECT pg_postmaster_start_time()::text') != "$prior" ]] || return 2
 done
 [[ $(reg -At -c 'SELECT (pg_control_system()).system_identifier::text') == "$ids" && $(a_civ -At -c 'SELECT (pg_control_system()).system_identifier::text') == "$after" ]]
}
