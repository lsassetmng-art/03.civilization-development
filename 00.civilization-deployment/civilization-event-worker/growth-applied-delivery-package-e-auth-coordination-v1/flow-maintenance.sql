-- Maintenance role can only invoke the frozen flow purge, never read or write raw flow rows.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF current_user<>'civilization_oauth_flow_owner' OR current_setting('civilization.oauth_flow_maintenance_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'FLOW_MAINT_INSTALL_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles r WHERE rolname='civilization_oauth_flow_maintenance_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member=r.oid OR m.roleid=r.oid)) THEN RAISE EXCEPTION 'FLOW_MAINT_ROLE_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('civilization_oauth_flow.purge_v1(integer)') AND p.proowner=current_user::regrole AND NOT p.prosecdef AND md5(p.prosrc)='88788b967dbbfc0a9fb5d79ee6354a87') THEN RAISE EXCEPTION 'FLOW_MAINT_ORIGINAL_DENIED' USING ERRCODE='42501'; END IF;
END $gate$;
CREATE FUNCTION civilization_oauth_flow.maintenance_purge_v1(p_limit integer) RETURNS integer LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
 SELECT civilization_oauth_flow.purge_v1(p_limit)
$f$;
REVOKE ALL ON FUNCTION civilization_oauth_flow.maintenance_purge_v1(integer) FROM PUBLIC,civilization_oauth_flow_runtime_v1,civilization_oauth_flow_maintenance_v1;
GRANT USAGE ON SCHEMA civilization_oauth_flow TO civilization_oauth_flow_maintenance_v1;
GRANT EXECUTE ON FUNCTION civilization_oauth_flow.maintenance_purge_v1(integer) TO civilization_oauth_flow_maintenance_v1;
COMMIT;
