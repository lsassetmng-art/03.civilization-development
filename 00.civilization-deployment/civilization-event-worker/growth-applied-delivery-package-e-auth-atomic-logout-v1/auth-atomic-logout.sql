-- Install only as part of coordinated auth-owner cutover, before legacy sessions are admitted.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF NOT (SELECT rolsuper FROM pg_roles WHERE rolname=current_user) OR current_setting('civilization.auth_atomic_logout_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'AUTH_LOGOUT_INSTALL_DENIED' USING ERRCODE='42501'; END IF;
 IF to_regprocedure('civilization_auth.atomic_logout_v1(text,uuid)') IS NOT NULL OR to_regclass('civilization_auth.atomic_receipt_session_hash_v1') IS NOT NULL THEN RAISE EXCEPTION 'AUTH_LOGOUT_ALREADY_INSTALLED' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM pg_proc p JOIN (VALUES
 ('civilization_auth.revoke_session(text,uuid)','civilization_auth_owner','6d21f287d7d15ab4a50508c6033c6867'),
 ('civilization_auth_coord.atomic_lock_v1(text,text,text,boolean)','civilization_auth_coord_owner','c02a8df9cb0c9245ce37ba8dd995c6b3'),
 ('civilization_auth_coord.atomic_finish_v1(text,text,text,text)','civilization_auth_coord_owner','8b8a54d7681d2b2cca8dd5535118e543')
 ) AS e(sig,owner_name,pin) ON p.oid=to_regprocedure(e.sig) WHERE p.proowner=to_regrole(e.owner_name) AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(p.prosrc)=e.pin)<>3 THEN RAISE EXCEPTION 'AUTH_LOGOUT_BASELINE_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT has_function_privilege('civilization_auth_runtime','civilization_auth.revoke_session(text,uuid)','EXECUTE') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid=to_regprocedure('civilization_auth.revoke_session(text,uuid)') AND a.grantee<>p.proowner AND NOT(a.grantee='civilization_auth_runtime'::regrole AND NOT a.is_grantable)) THEN RAISE EXCEPTION 'AUTH_LOGOUT_OLD_ACL_DENIED' USING ERRCODE='42501'; END IF;
 LOCK TABLE civilization_auth_coord.browser_v1 IN ACCESS EXCLUSIVE MODE;
 LOCK TABLE civilization_auth.session IN ACCESS EXCLUSIVE MODE;
 LOCK TABLE civilization_auth.atomic_receipt_v1 IN ACCESS EXCLUSIVE MODE;
 IF EXISTS(SELECT 1 FROM civilization_auth.session s WHERE s.revoked_at IS NULL AND s.expires_at>clock_timestamp() AND NOT EXISTS(SELECT 1 FROM civilization_auth.atomic_receipt_v1 r WHERE r.session_id=s.session_id AND r.session_hash=s.token_hash AND r.kind IN ('password','oauth'))) THEN RAISE EXCEPTION 'AUTH_LOGOUT_LEGACY_SESSION_DENIED' USING ERRCODE='42501'; END IF;
END $gate$;
SET LOCAL ROLE civilization_auth_owner;
CREATE UNIQUE INDEX atomic_receipt_session_hash_v1 ON civilization_auth.atomic_receipt_v1(session_hash) WHERE session_hash IS NOT NULL;
CREATE FUNCTION civilization_auth.atomic_logout_v1(p_hash text,p_corr uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r civilization_auth.atomic_receipt_v1%ROWTYPE; locked jsonb; revoked boolean;
BEGIN
 IF coalesce(p_hash,'') !~ '^[0-9a-f]{64}$' OR p_corr IS NULL OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'AUTH_LOGOUT_FENCE' USING ERRCODE='42501'; END IF;
 SELECT * INTO r FROM civilization_auth.atomic_receipt_v1 WHERE session_hash=p_hash AND kind IN ('password','oauth');
 IF NOT FOUND THEN RETURN false; END IF;
 -- Exact immutable issuance receipt; same browser-first lock order as issue and recovery.
 locked:=civilization_auth_coord.atomic_lock_v1(r.epoch,r.attempt,NULL,true);
 IF locked->>'phase'='retired' THEN
  IF EXISTS(SELECT 1 FROM civilization_auth.session WHERE session_id=r.session_id AND token_hash=p_hash AND revoked_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'AUTH_LOGOUT_EVIDENCE_MISMATCH' USING ERRCODE='42501'; END IF;
  RETURN false;
 END IF;
 IF locked->>'phase' IS DISTINCT FROM 'active' OR locked->>'session_hash' IS DISTINCT FROM p_hash OR NOT EXISTS(SELECT 1 FROM civilization_auth.session WHERE session_id=r.session_id AND token_hash=p_hash) THEN RAISE EXCEPTION 'AUTH_LOGOUT_EVIDENCE_MISMATCH' USING ERRCODE='42501'; END IF;
 revoked:=civilization_auth.revoke_session(p_hash,p_corr);
 IF EXISTS(SELECT 1 FROM civilization_auth.session WHERE session_id=r.session_id AND token_hash=p_hash AND revoked_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'AUTH_LOGOUT_REVOCATION_NOT_PROVEN' USING ERRCODE='42501'; END IF;
 PERFORM civilization_auth_coord.atomic_finish_v1(r.epoch,r.attempt,'retired',NULL);
 RETURN revoked;
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.atomic_logout_v1(text,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_auth.atomic_logout_v1(text,uuid) TO civilization_auth_runtime;
REVOKE EXECUTE ON FUNCTION civilization_auth.revoke_session(text,uuid) FROM PUBLIC,civilization_auth_runtime;
RESET ROLE;
COMMIT;
