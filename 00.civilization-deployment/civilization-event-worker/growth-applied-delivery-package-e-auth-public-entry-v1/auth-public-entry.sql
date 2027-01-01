-- Additive public entry admission. Shared global bucket and replay ledger, distinct role.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF current_user<>'civilization_auth_coord_owner' OR current_setting('civilization.auth_public_entry_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'AUTH_PUBLIC_ENTRY_INSTALL_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles r WHERE r.rolname='civilization_auth_epoch_entry_v1' AND NOT r.rolcanlogin AND NOT r.rolinherit AND NOT r.rolsuper AND NOT r.rolbypassrls AND NOT r.rolcreaterole AND NOT r.rolcreatedb AND NOT r.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member=r.oid OR m.roleid=r.oid)) THEN RAISE EXCEPTION 'AUTH_PUBLIC_ENTRY_ROLE_DENIED' USING ERRCODE='42501'; END IF;
 IF to_regprocedure('civilization_auth_coord.admit_epoch_entry_v1(text,text,text,bigint)') IS NOT NULL THEN RAISE EXCEPTION 'AUTH_PUBLIC_ENTRY_ALREADY_INSTALLED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('civilization_auth_coord.admit_v1(text,text,text,bigint)') AND p.proowner=current_user::regrole AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(p.prosrc)='f0e2d6b2d39c618d2dee1566cb5bb5f1') OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('civilization_auth_coord.approve_epoch_v1(text,text,text,text)') AND p.proowner=current_user::regrole AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(p.prosrc)='53a13135458eea1f4dadc3215f3cb846') THEN RAISE EXCEPTION 'AUTH_PUBLIC_ENTRY_BASELINE_DENIED' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM pg_class c WHERE c.oid IN ('civilization_auth_coord.rate_v1'::regclass,'civilization_auth_coord.proof_v1'::regclass,'civilization_auth_coord.epoch_approval_v1'::regclass) AND c.relowner=current_user::regrole AND c.relrowsecurity AND c.relforcerowsecurity)<>3 THEN RAISE EXCEPTION 'AUTH_PUBLIC_ENTRY_BASELINE_DENIED' USING ERRCODE='42501'; END IF;
END $gate$;
CREATE FUNCTION civilization_auth_coord.admit_epoch_entry_v1(p_route text,p_source text,p_proof text,p_issued bigint) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE n bigint; b bigint; cap integer; c integer;
BEGIN
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint; b:=n/60;
 cap:=CASE p_route WHEN 'epoch_challenge' THEN 5 WHEN 'epoch_bootstrap' THEN 3 ELSE 0 END;
 IF cap=0 OR coalesce(p_source,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_proof,'') !~ '^[0-9a-f]{64}$' OR p_issued IS NULL OR p_issued<n-30 OR p_issued>n+5 THEN RETURN false; END IF;
 INSERT INTO civilization_auth_coord.rate_v1 AS r VALUES(b,'global','',1) ON CONFLICT(minute,route,source) DO UPDATE SET hits=r.hits+1 WHERE r.hits<60;
 GET DIAGNOSTICS c=ROW_COUNT; IF c<>1 THEN RETURN false; END IF;
 INSERT INTO civilization_auth_coord.proof_v1 VALUES(p_proof,n) ON CONFLICT DO NOTHING;
 GET DIAGNOSTICS c=ROW_COUNT; IF c<>1 THEN RETURN false; END IF;
 INSERT INTO civilization_auth_coord.rate_v1 AS r VALUES(b,p_route,p_source,1) ON CONFLICT(minute,route,source) DO UPDATE SET hits=r.hits+1 WHERE r.hits<cap;
 GET DIAGNOSTICS c=ROW_COUNT; RETURN c=1;
END $f$;
REVOKE ALL ON FUNCTION civilization_auth_coord.admit_epoch_entry_v1(text,text,text,bigint) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth_coord TO civilization_auth_epoch_entry_v1;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.admit_epoch_entry_v1(text,text,text,bigint) TO civilization_auth_epoch_entry_v1;
COMMIT;
