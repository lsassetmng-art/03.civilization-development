# Only sourced after the verified disposable split and before any C SQL install.
d_deny_dir="$stage/r37c/growth-applied-delivery-package-d-business-coinstall-v3"
d_check_cluster persona; d_check_cluster civilization
[[ $(reg -At -c 'SELECT (pg_control_system()).system_identifier::text') == "$oldid" && $(a_civ -At -c 'SELECT (pg_control_system()).system_identifier::text') != "$oldid" ]]
# The original Persona fixture definitions are preserved, including its local service_role BYPASSRLS.
d_persona_auth_role_digest(){ reg -At -c "SELECT encode(sha256(convert_to(jsonb_agg(jsonb_build_array(oid,rolname,rolcanlogin,rolinherit,rolsuper,rolcreaterole,rolcreatedb,rolreplication,rolbypassrls,rolconnlimit,rolvaliduntil,(SELECT v.rolconfig FROM pg_roles v WHERE v.oid=r.oid),rolpassword IS NULL) ORDER BY rolname)::text,'UTF8')),'hex') FROM pg_authid r WHERE rolname IN('anon','authenticated','service_role')"; }
[[ $(reg -At -c "SELECT count(*)=3 AND bool_and(NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication AND rolbypassrls=(rolname='service_role') AND rolpassword IS NULL) FROM pg_authid WHERE rolname IN('anon','authenticated','service_role')") == t ]]
d_persona_auth_before=$(d_persona_auth_role_digest); [[ $d_persona_auth_before =~ ^[0-9a-f]{64}$ ]]
# A failed unapproved install must create no role; original SQL is not modified.
a_install a_civ "$d_deny_dir/denial-principals.sql" civilization.r37d_denial_principals_fixture_approved "SELECT count(*)=0 FROM pg_roles WHERE rolname IN('anon','authenticated','service_role')" R37D_DENIAL_PRINCIPALS_INSTALL_DENIED
[[ $(a_civ -At -f "$d_deny_dir/denial-principals-check.sql") == t ]] || { echo R37D_HOLD_DENIAL_ROLE_CATALOG; return 2; }
echo R37D_BUSINESS_DENIAL_PRINCIPALS=PASS
# Recheck after all C tests and independent restart; no direct or PUBLIC recovery access.
d_verify_denial_principals(){
 d_check_cluster persona; d_check_cluster civilization
 [[ $(d_persona_auth_role_digest) == "$d_persona_auth_before" ]] || { echo R37D_HOLD_PERSONA_AUTH_ROLE_DRIFT; return 2; }
 [[ $(a_civ -At -f "$d_deny_dir/denial-principals-check.sql") == t ]] || { echo R37D_HOLD_DENIAL_ROLE_DRIFT; return 2; }
 [[ $(a_civ -At -c "SELECT count(*)=3 AND bool_and(NOT has_function_privilege(rolname,'civilization_r37c_delivery.c_recovery_receipt_v1(jsonb)','EXECUTE') AND NOT has_schema_privilege(rolname,'civilization_r37c_delivery','USAGE')) FROM pg_roles WHERE rolname IN('anon','authenticated','service_role')") == t ]] || { echo R37D_HOLD_DENIAL_RECOVERY_ACL; return 2; }
 echo R37D_BUSINESS_DENIAL_PRINCIPALS_AFTER_RESTART=PASS
}
