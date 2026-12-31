-- Additive owner cutover. Execute only in isolated PG17 or approved coordinated deployment.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF NOT (SELECT rolsuper FROM pg_roles WHERE rolname=current_user) OR current_setting('civilization.auth_atomic_owner_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'AUTH_ATOMIC_INSTALL_DENIED' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM pg_roles r WHERE r.rolname IN ('civilization_auth_atomic_password_v1','civilization_auth_atomic_oauth_v1','civilization_auth_atomic_signup_v1','civilization_auth_atomic_recovery_v1') AND NOT r.rolcanlogin AND NOT r.rolinherit AND NOT r.rolsuper AND NOT r.rolbypassrls AND NOT r.rolcreaterole AND NOT r.rolcreatedb AND NOT r.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member=r.oid OR m.roleid=r.oid))<>4 THEN RAISE EXCEPTION 'AUTH_ATOMIC_ROLE_DENIED' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM pg_class WHERE relnamespace='civilization_auth'::regnamespace AND relname='atomic_receipt_v1') THEN RAISE EXCEPTION 'AUTH_ATOMIC_ALREADY_INSTALLED'; END IF;
 -- Do not accept epochs which might have used the old uncorrelated issuance path.
 LOCK TABLE civilization_auth_coord.browser_v1 IN ACCESS EXCLUSIVE MODE;
 LOCK TABLE civilization_auth_coord.attempt_v1 IN ACCESS EXCLUSIVE MODE;
 IF EXISTS(SELECT 1 FROM civilization_auth_coord.browser_v1) OR EXISTS(SELECT 1 FROM civilization_auth_coord.attempt_v1) THEN RAISE EXCEPTION 'AUTH_ATOMIC_LEGACY_EPOCH_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.rotate_password_session(uuid,uuid,text,integer,uuid,text)') AND proowner='civilization_auth_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(prosrc)='fbc2c085ce74ac11ab68805a2d836c52') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.oid=to_regprocedure('civilization_auth.rotate_password_session(uuid,uuid,text,integer,uuid,text)') AND x.grantee<>p.proowner AND NOT(x.grantee='civilization_auth_runtime'::regrole AND NOT x.is_grantable)) OR NOT has_function_privilege('civilization_auth_runtime','civilization_auth.rotate_password_session(uuid,uuid,text,integer,uuid,text)','EXECUTE') THEN RAISE EXCEPTION 'AUTH_ATOMIC_ORIGINAL_MISMATCH' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.register_password_account(text,text,text,text,jsonb,text,text,bigint,uuid)') AND proowner='civilization_auth_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(prosrc)='a7794a3bf4c57a18a307912bb3387472') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.oid=to_regprocedure('civilization_auth.register_password_account(text,text,text,text,jsonb,text,text,bigint,uuid)') AND x.grantee<>p.proowner AND NOT(x.grantee='civilization_auth_runtime'::regrole AND NOT x.is_grantable)) OR NOT has_function_privilege('civilization_auth_runtime','civilization_auth.register_password_account(text,text,text,text,jsonb,text,text,bigint,uuid)','EXECUTE') THEN RAISE EXCEPTION 'AUTH_ATOMIC_ORIGINAL_MISMATCH' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.revoke_session(text,uuid)') AND proowner='civilization_auth_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(prosrc)='6d21f287d7d15ab4a50508c6033c6867') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.oid=to_regprocedure('civilization_auth.revoke_session(text,uuid)') AND x.grantee<>p.proowner AND NOT(x.grantee='civilization_auth_runtime'::regrole AND NOT x.is_grantable)) OR NOT has_function_privilege('civilization_auth_runtime','civilization_auth.revoke_session(text,uuid)','EXECUTE') THEN RAISE EXCEPTION 'AUTH_ATOMIC_ORIGINAL_MISMATCH' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.issue_password_session(uuid,uuid,text,integer,uuid)') AND proowner='civilization_auth_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(prosrc)='40162156fda0845c336440b6d506d040') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.oid=to_regprocedure('civilization_auth.issue_password_session(uuid,uuid,text,integer,uuid)') AND x.grantee<>p.proowner) THEN RAISE EXCEPTION 'AUTH_ATOMIC_ORIGINAL_MISMATCH' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.rotate_oauth_session_v1(text,text,text,timestamptz,text,integer,uuid,text)') AND proowner='civilization_auth_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(prosrc)='c25e36686c8f9a6e4f87a7294b57d306') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.oid=to_regprocedure('civilization_auth.rotate_oauth_session_v1(text,text,text,timestamptz,text,integer,uuid,text)') AND x.grantee<>p.proowner AND NOT(x.grantee='civilization_auth_oauth_issuer_v1'::regrole AND NOT x.is_grantable)) OR NOT has_function_privilege('civilization_auth_oauth_issuer_v1','civilization_auth.rotate_oauth_session_v1(text,text,text,timestamptz,text,integer,uuid,text)','EXECUTE') THEN RAISE EXCEPTION 'AUTH_ATOMIC_ORIGINAL_MISMATCH' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth_coord.settle_v1(text,text,text,text)') AND proowner='civilization_auth_coord_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(prosrc)='01e3b311fe1b2ca474818ae5147bac6d') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.oid=to_regprocedure('civilization_auth_coord.settle_v1(text,text,text,text)') AND x.grantee<>p.proowner AND NOT(x.grantee='civilization_auth_coord_lifecycle_v1'::regrole AND NOT x.is_grantable)) OR NOT has_function_privilege('civilization_auth_coord_lifecycle_v1','civilization_auth_coord.settle_v1(text,text,text,text)','EXECUTE') THEN RAISE EXCEPTION 'AUTH_ATOMIC_ORIGINAL_MISMATCH' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth_coord.retire_v1(text,text)') AND proowner='civilization_auth_coord_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(prosrc)='2014b80736ea1ae3f0365e6dc65be8c7') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.oid=to_regprocedure('civilization_auth_coord.retire_v1(text,text)') AND x.grantee<>p.proowner AND NOT(x.grantee='civilization_auth_coord_lifecycle_v1'::regrole AND NOT x.is_grantable)) OR NOT has_function_privilege('civilization_auth_coord_lifecycle_v1','civilization_auth_coord.retire_v1(text,text)','EXECUTE') THEN RAISE EXCEPTION 'AUTH_ATOMIC_ORIGINAL_MISMATCH' USING ERRCODE='42501'; END IF;
END $gate$;
SET LOCAL ROLE civilization_auth_coord_owner;
-- All issuance/recovery takes the same browser row lock. This function never creates an epoch.
CREATE FUNCTION civilization_auth_coord.atomic_lock_v1(p_epoch text,p_attempt text,p_kind text,p_recover boolean) RETURNS jsonb
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r civilization_auth_coord.browser_v1%ROWTYPE; k text; n bigint;
BEGIN
 IF coalesce(p_epoch,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_attempt,'') !~ '^[0-9a-f]{64}$' OR p_recover IS NULL OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'AUTH_ATOMIC_FENCE' USING ERRCODE='42501'; END IF;
 SELECT * INTO r FROM civilization_auth_coord.browser_v1 WHERE epoch=p_epoch FOR UPDATE;
 IF NOT FOUND OR r.attempt IS DISTINCT FROM p_attempt THEN RAISE EXCEPTION 'AUTH_ATOMIC_FENCE' USING ERRCODE='42501'; END IF;
 SELECT kind INTO k FROM civilization_auth_coord.attempt_v1 WHERE epoch=p_epoch AND attempt=p_attempt;
 IF NOT FOUND THEN RAISE EXCEPTION 'AUTH_ATOMIC_FENCE' USING ERRCODE='42501'; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF p_recover THEN
  IF p_kind IS NOT NULL OR r.phase NOT IN ('running','uncertain','active','retired') THEN RAISE EXCEPTION 'AUTH_ATOMIC_FENCE' USING ERRCODE='42501'; END IF;
 ELSE
  IF r.phase<>'running' OR k IS DISTINCT FROM p_kind OR n<r.created OR n>=r.expires THEN RAISE EXCEPTION 'AUTH_ATOMIC_FENCE' USING ERRCODE='42501'; END IF;
 END IF;
 RETURN jsonb_build_object('phase',r.phase,'session_hash',r.session_hash);
END $f$;
CREATE FUNCTION civilization_auth_coord.atomic_finish_v1(p_epoch text,p_attempt text,p_phase text,p_hash text) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE c integer;
BEGIN
 IF coalesce(p_phase,'') NOT IN ('active','retired') OR (p_phase='active' AND coalesce(p_hash,'') !~ '^[0-9a-f]{64}$') OR (p_phase='retired' AND p_hash IS NOT NULL) THEN RAISE EXCEPTION 'AUTH_ATOMIC_FENCE' USING ERRCODE='42501'; END IF;
 UPDATE civilization_auth_coord.browser_v1 SET phase=p_phase,session_hash=p_hash,pending_until=NULL WHERE epoch=p_epoch AND attempt=p_attempt AND ((p_phase='active' AND phase='running') OR (p_phase='retired' AND phase IN ('running','uncertain','active','retired')));
 GET DIAGNOSTICS c=ROW_COUNT; IF c<>1 THEN RAISE EXCEPTION 'AUTH_ATOMIC_FENCE' USING ERRCODE='42501'; END IF;
END $f$;
REVOKE ALL ON FUNCTION civilization_auth_coord.atomic_lock_v1(text,text,text,boolean),civilization_auth_coord.atomic_finish_v1(text,text,text,text) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth_coord TO civilization_auth_owner;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.atomic_lock_v1(text,text,text,boolean),civilization_auth_coord.atomic_finish_v1(text,text,text,text) TO civilization_auth_owner;
-- Remove legacy uncorrelated settlement and retirement authority. Owner-only helpers replace it.
REVOKE EXECUTE ON FUNCTION civilization_auth_coord.settle_v1(text,text,text,text),civilization_auth_coord.retire_v1(text,text) FROM PUBLIC,civilization_auth_coord_lifecycle_v1;
RESET ROLE;
SET LOCAL ROLE civilization_auth_owner;
CREATE TABLE civilization_auth.atomic_receipt_v1 (
 attempt text COLLATE "C" PRIMARY KEY CHECK(attempt ~ '^[0-9a-f]{64}$'),
 epoch text COLLATE "C" NOT NULL CHECK(epoch ~ '^[0-9a-f]{64}$'),
 kind text NOT NULL CHECK(kind IN ('password','oauth','signup','fence')),
 correlation_id uuid NOT NULL UNIQUE,
 session_id uuid REFERENCES civilization_auth.session(session_id),
 session_hash text COLLATE "C" CHECK(session_hash ~ '^[0-9a-f]{64}$'),
 account_id uuid REFERENCES civilization_auth.account(account_id),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK ((kind IN ('password','oauth') AND session_id IS NOT NULL AND session_hash IS NOT NULL AND account_id IS NULL) OR (kind='signup' AND session_id IS NULL AND session_hash IS NULL AND account_id IS NOT NULL) OR (kind='fence' AND session_id IS NULL AND session_hash IS NULL AND account_id IS NULL))
);
CREATE INDEX atomic_receipt_epoch_v1 ON civilization_auth.atomic_receipt_v1(epoch);
ALTER TABLE civilization_auth.atomic_receipt_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE civilization_auth.atomic_receipt_v1 FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_read ON civilization_auth.atomic_receipt_v1 FOR SELECT TO civilization_auth_owner USING(true);
CREATE POLICY owner_insert ON civilization_auth.atomic_receipt_v1 FOR INSERT TO civilization_auth_owner WITH CHECK(true);
CREATE TRIGGER atomic_receipt_immutable BEFORE UPDATE OR DELETE ON civilization_auth.atomic_receipt_v1 FOR EACH ROW EXECUTE FUNCTION civilization_auth.reject_mutation();
CREATE TRIGGER atomic_receipt_no_truncate BEFORE TRUNCATE ON civilization_auth.atomic_receipt_v1 FOR EACH STATEMENT EXECUTE FUNCTION civilization_auth.reject_mutation();
REVOKE ALL ON civilization_auth.atomic_receipt_v1 FROM PUBLIC,civilization_auth_runtime,civilization_auth_oauth_issuer_v1,civilization_auth_atomic_password_v1,civilization_auth_atomic_oauth_v1,civilization_auth_atomic_signup_v1,civilization_auth_atomic_recovery_v1;
CREATE FUNCTION civilization_auth.atomic_password_v1(p_epoch text,p_attempt text,p_account uuid,p_credential uuid,p_hash text,p_ttl integer,p_corr uuid) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE sid uuid;
BEGIN
 PERFORM civilization_auth_coord.atomic_lock_v1(p_epoch,p_attempt,'password',false);
 sid:=civilization_auth.rotate_password_session(p_account,p_credential,p_hash,p_ttl,p_corr,NULL);
 INSERT INTO civilization_auth.atomic_receipt_v1(attempt,epoch,kind,correlation_id,session_id,session_hash) VALUES(p_attempt,p_epoch,'password',p_corr,sid,p_hash);
 PERFORM civilization_auth_coord.atomic_finish_v1(p_epoch,p_attempt,'active',p_hash);
 RETURN sid;
END $f$;
CREATE FUNCTION civilization_auth.atomic_oauth_v1(p_epoch text,p_attempt text,p_provider text,p_subject text,p_proof text,p_verified timestamptz,p_hash text,p_ttl integer,p_corr uuid) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE sid uuid;
BEGIN
 PERFORM civilization_auth_coord.atomic_lock_v1(p_epoch,p_attempt,'oauth',false);
 sid:=civilization_auth.rotate_oauth_session_v1(p_provider,p_subject,p_proof,p_verified,p_hash,p_ttl,p_corr,NULL);
 INSERT INTO civilization_auth.atomic_receipt_v1(attempt,epoch,kind,correlation_id,session_id,session_hash) VALUES(p_attempt,p_epoch,'oauth',p_corr,sid,p_hash);
 PERFORM civilization_auth_coord.atomic_finish_v1(p_epoch,p_attempt,'active',p_hash);
 RETURN sid;
END $f$;
CREATE FUNCTION civilization_auth.atomic_signup_v1(p_epoch text,p_attempt text,p_cid text,p_identifier text,p_name text,p_password text,p_legal jsonb,p_ref text,p_basis text,p_version bigint,p_corr uuid) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE aid uuid;
BEGIN
 PERFORM civilization_auth_coord.atomic_lock_v1(p_epoch,p_attempt,'signup',false);
 aid:=civilization_auth.register_password_account(p_cid,p_identifier,p_name,p_password,p_legal,p_ref,p_basis,p_version,p_corr);
 INSERT INTO civilization_auth.atomic_receipt_v1(attempt,epoch,kind,correlation_id,account_id) VALUES(p_attempt,p_epoch,'signup',p_corr,aid);
 PERFORM civilization_auth_coord.atomic_finish_v1(p_epoch,p_attempt,'retired',NULL);
 RETURN aid;
END $f$;
-- Explicit trusted owner recovery, not public browser access. Never returns identity, hashes or tokens.
CREATE FUNCTION civilization_auth.atomic_recover_v1(p_epoch text,p_attempt text,p_corr uuid) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE phase text; locked jsonb; r civilization_auth.atomic_receipt_v1%ROWTYPE; s civilization_auth.session%ROWTYPE;
BEGIN
 IF p_corr IS NULL THEN RAISE EXCEPTION 'AUTH_ATOMIC_FENCE' USING ERRCODE='42501'; END IF;
 locked:=civilization_auth_coord.atomic_lock_v1(p_epoch,p_attempt,NULL,true); phase:=locked->>'phase';
 SELECT * INTO r FROM civilization_auth.atomic_receipt_v1 WHERE epoch=p_epoch AND attempt=p_attempt;
 IF NOT FOUND THEN
  IF phase NOT IN ('running','uncertain') THEN RAISE EXCEPTION 'AUTH_ATOMIC_EVIDENCE_MISSING' USING ERRCODE='42501'; END IF;
  INSERT INTO civilization_auth.atomic_receipt_v1(attempt,epoch,kind,correlation_id) VALUES(p_attempt,p_epoch,'fence',p_corr);
  PERFORM civilization_auth_coord.atomic_finish_v1(p_epoch,p_attempt,'retired',NULL); RETURN 'fenced_no_issue';
 END IF;
 IF r.kind IN ('password','oauth') THEN
  IF phase NOT IN ('active','retired') OR (phase='active' AND (locked->>'session_hash') IS DISTINCT FROM r.session_hash) THEN RAISE EXCEPTION 'AUTH_ATOMIC_EVIDENCE_MISMATCH' USING ERRCODE='42501'; END IF;
  SELECT * INTO s FROM civilization_auth.session WHERE session_id=r.session_id AND token_hash=r.session_hash;
  IF NOT FOUND THEN RAISE EXCEPTION 'AUTH_ATOMIC_EVIDENCE_MISMATCH' USING ERRCODE='42501'; END IF;
  -- Do not revoke a different session; verify state after the existing authoritative revoke function.
  PERFORM civilization_auth.revoke_session(r.session_hash,p_corr);
  IF EXISTS(SELECT 1 FROM civilization_auth.session WHERE session_id=r.session_id AND revoked_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'AUTH_ATOMIC_REVOCATION_NOT_PROVEN' USING ERRCODE='42501'; END IF;
  PERFORM civilization_auth_coord.atomic_finish_v1(p_epoch,p_attempt,'retired',NULL); RETURN 'session_inactive';
 END IF;
 IF phase<>'retired' THEN RAISE EXCEPTION 'AUTH_ATOMIC_EVIDENCE_MISMATCH' USING ERRCODE='42501'; END IF;
 IF r.kind='signup' THEN RETURN 'registered'; END IF;
 RETURN 'fenced_no_issue';
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.atomic_password_v1(text,text,uuid,uuid,text,integer,uuid),civilization_auth.atomic_oauth_v1(text,text,text,text,text,timestamptz,text,integer,uuid),civilization_auth.atomic_signup_v1(text,text,text,text,text,text,jsonb,text,text,bigint,uuid),civilization_auth.atomic_recover_v1(text,text,uuid) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth TO civilization_auth_atomic_password_v1,civilization_auth_atomic_oauth_v1,civilization_auth_atomic_signup_v1,civilization_auth_atomic_recovery_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.atomic_password_v1(text,text,uuid,uuid,text,integer,uuid) TO civilization_auth_atomic_password_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.atomic_oauth_v1(text,text,text,text,text,timestamptz,text,integer,uuid) TO civilization_auth_atomic_oauth_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.atomic_signup_v1(text,text,text,text,text,text,jsonb,text,text,bigint,uuid) TO civilization_auth_atomic_signup_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.atomic_recover_v1(text,text,uuid) TO civilization_auth_atomic_recovery_v1;
-- No uncorrelated creation by the prior runtime/issuer after cutover. No old runtime compatibility implied.
REVOKE EXECUTE ON FUNCTION civilization_auth.rotate_password_session(uuid,uuid,text,integer,uuid,text),civilization_auth.register_password_account(text,text,text,text,jsonb,text,text,bigint,uuid) FROM PUBLIC,civilization_auth_runtime;
REVOKE EXECUTE ON FUNCTION civilization_auth.rotate_oauth_session_v1(text,text,text,timestamptz,text,integer,uuid,text) FROM PUBLIC,civilization_auth_oauth_issuer_v1;
RESET ROLE;
COMMIT;
