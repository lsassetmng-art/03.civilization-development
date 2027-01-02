-- Add-only successor: atomically fence a never-started request or resolve the exact existing unissued operation.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF NOT (SELECT rolsuper FROM pg_roles WHERE rolname=current_user) OR current_setting('civilization.auth_public_unissued_recovery_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'PUBLIC_UNISSUED_INSTALL_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles r WHERE r.rolname='civilization_auth_unissued_public_v2' AND NOT r.rolcanlogin AND NOT r.rolinherit AND NOT r.rolsuper AND NOT r.rolbypassrls AND NOT r.rolcreaterole AND NOT r.rolcreatedb AND NOT r.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member=r.oid OR m.roleid=r.oid)) THEN RAISE EXCEPTION 'PUBLIC_UNISSUED_ROLE_DENIED'; END IF;
 IF to_regprocedure('civilization_auth_coord.prepare_unissued_recovery_v1(text,text,text)') IS NOT NULL OR to_regprocedure('civilization_auth.recover_unissued_public_v2(text,text,text,uuid)') IS NOT NULL THEN RAISE EXCEPTION 'PUBLIC_UNISSUED_ALREADY_INSTALLED'; END IF;
 IF (SELECT count(*) FROM pg_proc p JOIN (VALUES ('civilization_auth_coord.begin_v1(text,text,text)','civilization_auth_coord_owner','128fae888f6e56c05b673e473d0de3fb'),('civilization_auth_coord.atomic_lock_v1(text,text,text,boolean)','civilization_auth_coord_owner','c02a8df9cb0c9245ce37ba8dd995c6b3'),('civilization_auth.atomic_recover_v1(text,text,uuid)','civilization_auth_owner','807a50ee431ea907eada634e5fb77b89'),('civilization_auth.recover_unissued_v1(text,text,uuid)','civilization_auth_owner','4c91f3d213e321c0106b0890100d71e6')) e(sig,owner_name,pin) ON p.oid=to_regprocedure(e.sig) WHERE p.proowner=to_regrole(e.owner_name) AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(p.prosrc)=e.pin)<>4 THEN RAISE EXCEPTION 'PUBLIC_UNISSUED_BASELINE_DENIED'; END IF;
END $gate$;
SET LOCAL ROLE civilization_auth_coord_owner;
CREATE FUNCTION civilization_auth_coord.prepare_unissued_recovery_v1(p_epoch text,p_attempt text,p_kind text) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r civilization_auth_coord.browser_v1%ROWTYPE; n bigint; c integer;
BEGIN
 IF coalesce(p_epoch,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_attempt,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_kind,'') NOT IN ('password','signup') OR current_setting('transaction_isolation')<>'read committed' THEN RETURN false; END IF;
 SELECT * INTO r FROM civilization_auth_coord.browser_v1 WHERE epoch=p_epoch FOR UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF n<r.created OR n>=r.expires THEN RETURN false; END IF;
 IF r.phase='ready' AND r.attempt IS NULL AND r.session_hash IS NULL THEN
  IF EXISTS(SELECT 1 FROM civilization_auth_coord.epoch_approval_v1 WHERE predecessor=p_epoch AND consumed IS NOT NULL) OR (SELECT count(*) FROM civilization_auth_coord.attempt_v1 WHERE epoch=p_epoch)>=32 THEN RETURN false; END IF;
  INSERT INTO civilization_auth_coord.attempt_v1 VALUES(p_attempt,p_epoch,p_kind,n) ON CONFLICT DO NOTHING;
  GET DIAGNOSTICS c=ROW_COUNT; IF c<>1 THEN RETURN false; END IF;
  UPDATE civilization_auth_coord.browser_v1 SET phase='running',attempt=p_attempt WHERE epoch=p_epoch AND phase='ready' AND attempt IS NULL;
  GET DIAGNOSTICS c=ROW_COUNT; IF c<>1 THEN RAISE EXCEPTION 'PUBLIC_UNISSUED_FENCE'; END IF;
  RETURN true;
 END IF;
 RETURN r.phase IN ('running','uncertain','active','retired') AND r.attempt=p_attempt AND EXISTS(SELECT 1 FROM civilization_auth_coord.attempt_v1 WHERE epoch=p_epoch AND attempt=p_attempt AND kind=p_kind);
END $f$;
REVOKE ALL ON FUNCTION civilization_auth_coord.prepare_unissued_recovery_v1(text,text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.prepare_unissued_recovery_v1(text,text,text) TO civilization_auth_owner;
RESET ROLE;
SET LOCAL ROLE civilization_auth_owner;
CREATE FUNCTION civilization_auth.recover_unissued_public_v2(p_epoch text,p_attempt text,p_kind text,p_corr uuid) RETURNS text
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
BEGIN
 IF p_corr IS NULL OR civilization_auth_coord.prepare_unissued_recovery_v1(p_epoch,p_attempt,p_kind) IS DISTINCT FROM true THEN RETURN 'blocked'; END IF;
 RETURN civilization_auth.recover_unissued_v1(p_epoch,p_attempt,p_corr);
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.recover_unissued_public_v2(text,text,text,uuid) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth TO civilization_auth_unissued_public_v2;
GRANT EXECUTE ON FUNCTION civilization_auth.recover_unissued_public_v2(text,text,text,uuid) TO civilization_auth_unissued_public_v2;
RESET ROLE;
COMMIT;
