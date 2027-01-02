-- Coordinated migration after auth-atomic-logout.sql. No public/admin revocation capability.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF NOT (SELECT rolsuper FROM pg_roles WHERE rolname=current_user) OR current_setting('civilization.auth_inactive_retirement_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'AUTH_INACTIVE_INSTALL_DENIED' USING ERRCODE='42501'; END IF;
 IF to_regprocedure('civilization_auth_coord.retire_inactive_batch_v1(integer)') IS NOT NULL OR to_regprocedure('civilization_auth.retire_if_inactive_v1(text,text,text)') IS NOT NULL OR EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid='civilization_auth_coord.browser_v1'::regclass AND attname='maintenance_due' AND NOT attisdropped) THEN RAISE EXCEPTION 'AUTH_INACTIVE_ALREADY_INSTALLED' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM pg_proc p JOIN (VALUES ('civilization_auth.atomic_logout_v1(text,uuid)','civilization_auth_owner','fc4cc8c506a21966646f4f70548220a2'),('civilization_auth_coord.atomic_lock_v1(text,text,text,boolean)','civilization_auth_coord_owner','c02a8df9cb0c9245ce37ba8dd995c6b3'),('civilization_auth_coord.purge_v1(integer)','civilization_auth_coord_owner','dd4ae69060c5f7e16e8ade6b76c03be3')) e(sig,owner_name,pin) ON p.oid=to_regprocedure(e.sig) WHERE p.proowner=to_regrole(e.owner_name) AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(p.prosrc)=e.pin)<>3 THEN RAISE EXCEPTION 'AUTH_INACTIVE_BASELINE_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT has_function_privilege('civilization_auth_coord_maintenance_v1','civilization_auth_coord.purge_v1(integer)','EXECUTE') OR has_function_privilege('civilization_auth_coord_maintenance_v1','civilization_auth.atomic_logout_v1(text,uuid)','EXECUTE') THEN RAISE EXCEPTION 'AUTH_INACTIVE_ROLE_DENIED' USING ERRCODE='42501'; END IF;
 LOCK TABLE civilization_auth_coord.browser_v1 IN ACCESS EXCLUSIVE MODE;
END $gate$;
SET LOCAL ROLE civilization_auth_owner;
CREATE FUNCTION civilization_auth.retire_if_inactive_v1(p_epoch text,p_attempt text,p_hash text) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $helper$
DECLARE locked jsonb; inactive boolean;
BEGIN
 IF coalesce(p_hash,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'AUTH_INACTIVE_FENCE' USING ERRCODE='42501'; END IF;
 locked:=civilization_auth_coord.atomic_lock_v1(p_epoch,p_attempt,NULL,true);
 IF locked->>'phase' IS DISTINCT FROM 'active' OR locked->>'session_hash' IS DISTINCT FROM p_hash THEN RAISE EXCEPTION 'AUTH_INACTIVE_FENCE' USING ERRCODE='42501'; END IF;
 SELECT (s.revoked_at IS NOT NULL OR s.expires_at<=clock_timestamp() OR a.account_status='disabled') INTO STRICT inactive
 FROM civilization_auth.atomic_receipt_v1 r JOIN civilization_auth.session s ON s.session_id=r.session_id AND s.token_hash=r.session_hash JOIN civilization_auth.account a ON a.account_id=s.account_id
 WHERE r.epoch=p_epoch AND r.attempt=p_attempt AND r.session_hash=p_hash AND r.kind IN ('password','oauth');
 IF NOT inactive THEN RETURN false; END IF;
 -- Only monotonic inactive states qualify. Reuse exact receipt-based revocation; false can mean already expired/revoked.
 PERFORM civilization_auth.atomic_logout_v1(p_hash,gen_random_uuid());
 locked:=civilization_auth_coord.atomic_lock_v1(p_epoch,p_attempt,NULL,true);
 IF locked->>'phase' IS DISTINCT FROM 'retired' OR locked->>'session_hash' IS NOT NULL THEN RAISE EXCEPTION 'AUTH_INACTIVE_RETIRE_NOT_PROVEN' USING ERRCODE='42501'; END IF;
 RETURN true;
END $helper$;
REVOKE ALL ON FUNCTION civilization_auth.retire_if_inactive_v1(text,text,text) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth TO civilization_auth_coord_owner;
GRANT EXECUTE ON FUNCTION civilization_auth.retire_if_inactive_v1(text,text,text) TO civilization_auth_coord_owner;
RESET ROLE;
SET LOCAL ROLE civilization_auth_coord_owner;
ALTER TABLE civilization_auth_coord.browser_v1 ADD COLUMN maintenance_due bigint NOT NULL DEFAULT 0 CHECK(maintenance_due>=0);
CREATE INDEX browser_active_maintenance_v1 ON civilization_auth_coord.browser_v1(maintenance_due,epoch) WHERE phase='active';
CREATE FUNCTION civilization_auth_coord.retire_inactive_batch_v1(p_limit integer) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $batch$
DECLARE b record; n bigint; examined integer:=0; retired integer:=0;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 100 OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'AUTH_INACTIVE_BATCH_DENIED' USING ERRCODE='42501'; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 FOR b IN SELECT epoch,attempt,session_hash FROM civilization_auth_coord.browser_v1 WHERE phase='active' AND maintenance_due<=n ORDER BY maintenance_due,epoch LIMIT p_limit FOR UPDATE SKIP LOCKED LOOP
  examined:=examined+1;
  IF civilization_auth.retire_if_inactive_v1(b.epoch,b.attempt,b.session_hash) THEN retired:=retired+1;
  ELSE UPDATE civilization_auth_coord.browser_v1 SET maintenance_due=n+60 WHERE epoch=b.epoch AND phase='active'; END IF;
 END LOOP;
 RETURN jsonb_build_object('examined',examined,'retired',retired);
END $batch$;
REVOKE ALL ON FUNCTION civilization_auth_coord.retire_inactive_batch_v1(integer) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.retire_inactive_batch_v1(integer) TO civilization_auth_coord_maintenance_v1;
RESET ROLE;
COMMIT;
