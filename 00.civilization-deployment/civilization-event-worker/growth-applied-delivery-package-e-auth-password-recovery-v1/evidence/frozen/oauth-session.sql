-- CivilizationOS auth owner migration: approved existing accounts only.
-- Install in isolated PG17 first. No production GO, no provider callback wiring.
BEGIN;
SET LOCAL search_path=pg_catalog,pg_temp;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF current_user<>'civilization_auth_owner'
 OR current_setting('civilization.auth_oauth_session_approved',true) IS DISTINCT FROM 'yes'
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='civilization_auth_oauth_issuer_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('civilization_auth_oauth_issuer_v1') OR roleid=to_regrole('civilization_auth_oauth_issuer_v1'))
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.resolve_session(text)') AND proowner=current_user::regrole AND md5(prosrc)='1c6cdcbd5a5347d719588a56da36a24e')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.revoke_session(text,uuid)') AND proowner=current_user::regrole AND md5(prosrc)='6d21f287d7d15ab4a50508c6033c6867')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.guard_session_update()') AND proowner=current_user::regrole AND md5(prosrc)='1bb35af31082b8587c3287f246b87097')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.issue_password_session(uuid,uuid,text,integer,uuid)') AND proowner=current_user::regrole AND md5(prosrc)='40162156fda0845c336440b6d506d040')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.issue_os_handoff(text,text,text,text,text)') AND proowner=current_user::regrole AND md5(prosrc)='5d4f07775810c27709cf46efe768a1cc')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.consume_os_handoff(text,text,text,text)') AND proowner=current_user::regrole AND md5(prosrc)='ff9194610cd298b8fb04896d206780d6')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.resolve_os_handoff_session_v2(text,text)') AND proowner=current_user::regrole AND md5(prosrc)='3dd7ba8c1baff1a33a2c9630eddd92dc')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.rotate_password_session(uuid,uuid,text,integer,uuid,text)') AND proowner=current_user::regrole AND md5(prosrc)='fbc2c085ce74ac11ab68805a2d836c52')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.lock_persona_binding_subject_v1(text)') AND proowner=current_user::regrole AND md5(prosrc)='f19d95779ba047890bae69273d2c6048')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.guard_account_update()') AND proowner=current_user::regrole AND md5(prosrc)='2eb311756eb3d158cb50cbbb4a64d4e7')
 THEN RAISE EXCEPTION 'OAUTH_INSTALL_DENIED' USING ERRCODE='42501'; END IF;
END $gate$;
LOCK TABLE civilization_auth.account, civilization_auth.oauth_binding, civilization_auth.session IN ACCESS EXCLUSIVE MODE;
DO $legacy$
BEGIN
 -- No provenance can be inferred for any previously issued OAuth session.
 IF EXISTS(SELECT 1 FROM civilization_auth.session WHERE login_method IN ('google','yahoo')) THEN
  RAISE EXCEPTION 'OAUTH_LEGACY_SESSION_MIGRATION_REQUIRED' USING ERRCODE='42501';
 END IF;
END $legacy$;
ALTER TABLE civilization_auth.oauth_binding ADD CONSTRAINT oauth_binding_identity_v1 UNIQUE(binding_id,account_id,provider_code);
ALTER TABLE civilization_auth.session ADD COLUMN oauth_binding_id uuid;
ALTER TABLE civilization_auth.session ADD CONSTRAINT oauth_session_provenance_v1 CHECK ((login_method='civilization' AND oauth_binding_id IS NULL) OR (login_method IN ('google','yahoo') AND oauth_binding_id IS NOT NULL));
ALTER TABLE civilization_auth.session ADD CONSTRAINT oauth_session_binding_v1 FOREIGN KEY(oauth_binding_id,account_id,login_method) REFERENCES civilization_auth.oauth_binding(binding_id,account_id,provider_code);
ALTER TABLE civilization_auth.session ADD CONSTRAINT oauth_session_proof_pair_v1 UNIQUE(session_id,oauth_binding_id);
CREATE INDEX oauth_session_binding_live_v1 ON civilization_auth.session(oauth_binding_id) WHERE revoked_at IS NULL;
CREATE TABLE civilization_auth.oauth_binding_approval_v1 (
 binding_id uuid PRIMARY KEY REFERENCES civilization_auth.oauth_binding(binding_id),
 evidence_sha256 text COLLATE "C" NOT NULL UNIQUE CHECK(evidence_sha256 ~ '^[0-9a-f]{64}$'),
 correlation_id uuid NOT NULL UNIQUE,
 approved_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE civilization_auth.oauth_binding_revocation_v1 (
 binding_id uuid PRIMARY KEY REFERENCES civilization_auth.oauth_binding(binding_id),
 evidence_sha256 text COLLATE "C" NOT NULL UNIQUE CHECK(evidence_sha256 ~ '^[0-9a-f]{64}$'),
 correlation_id uuid NOT NULL UNIQUE,
 revoked_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE TABLE civilization_auth.oauth_login_proof_v1 (
 proof_sha256 text COLLATE "C" PRIMARY KEY CHECK(proof_sha256 ~ '^[0-9a-f]{64}$'),
 binding_id uuid NOT NULL REFERENCES civilization_auth.oauth_binding(binding_id),
 session_id uuid NOT NULL UNIQUE,
 FOREIGN KEY(session_id,binding_id) REFERENCES civilization_auth.session(session_id,oauth_binding_id),
 correlation_id uuid NOT NULL UNIQUE,
 verified_at timestamptz NOT NULL,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK(verified_at<=recorded_at)
);
DO $pol$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['oauth_binding_approval_v1','oauth_binding_revocation_v1','oauth_login_proof_v1'] LOOP
  EXECUTE format('ALTER TABLE civilization_auth.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE civilization_auth.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON civilization_auth.%I FROM PUBLIC,civilization_auth_runtime,civilization_auth_oauth_issuer_v1',t);
  EXECUTE format('CREATE POLICY owner_read ON civilization_auth.%I FOR SELECT TO civilization_auth_owner USING(true)',t);
  EXECUTE format('CREATE POLICY owner_insert ON civilization_auth.%I FOR INSERT TO civilization_auth_owner WITH CHECK(true)',t);
  EXECUTE format('CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON civilization_auth.%I FOR EACH ROW EXECUTE FUNCTION civilization_auth.reject_mutation()',t);
  EXECUTE format('CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON civilization_auth.%I FOR EACH STATEMENT EXECUTE FUNCTION civilization_auth.reject_mutation()',t);
 END LOOP;
END $pol$;
CREATE POLICY oauth_owner_insert_v1 ON civilization_auth.oauth_binding FOR INSERT TO civilization_auth_owner WITH CHECK(binding_status='active' AND revoked_at IS NULL);
CREATE POLICY oauth_owner_revoke_v1 ON civilization_auth.oauth_binding FOR UPDATE TO civilization_auth_owner USING(binding_status='active') WITH CHECK(binding_status='revoked' AND revoked_at IS NOT NULL);
-- Disabled accounts cannot be re-enabled by the pinned account guard. A disabled account therefore needs no issuance lock.
CREATE FUNCTION civilization_auth.lock_oauth_revocation_account_v1(p_account uuid) RETURNS void LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,pg_temp AS $f$
BEGIN
 PERFORM 1 FROM civilization_auth.account a WHERE a.account_id=p_account AND a.account_status='active' FOR NO KEY UPDATE;
 IF FOUND THEN RETURN; END IF;
 IF NOT EXISTS(SELECT 1 FROM civilization_auth.account a WHERE a.account_id=p_account AND a.account_status='disabled') THEN RAISE EXCEPTION 'OAUTH_REVOCATION_ACCOUNT_LOCK_DENIED' USING ERRCODE='42501'; END IF;
END $f$;
CREATE FUNCTION civilization_auth.guard_oauth_binding_update_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
BEGIN
 IF OLD.binding_status<>'active' OR OLD.revoked_at IS NOT NULL OR NEW.binding_status<>'revoked' OR NEW.revoked_at IS NULL OR NEW.revoked_at<OLD.created_at OR (to_jsonb(OLD)-'binding_status'-'revoked_at') IS DISTINCT FROM (to_jsonb(NEW)-'binding_status'-'revoked_at') THEN RAISE EXCEPTION 'OAUTH_BINDING_IMMUTABLE' USING ERRCODE='42501'; END IF;
 PERFORM civilization_auth.lock_oauth_revocation_account_v1(OLD.account_id);
 IF NOT EXISTS(SELECT 1 FROM civilization_auth.oauth_binding_revocation_v1 r WHERE r.binding_id=OLD.binding_id AND r.revoked_at=NEW.revoked_at) THEN RAISE EXCEPTION 'OAUTH_REVOCATION_EVIDENCE_REQUIRED' USING ERRCODE='42501'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER oauth_binding_update_v1 BEFORE UPDATE ON civilization_auth.oauth_binding FOR EACH ROW EXECUTE FUNCTION civilization_auth.guard_oauth_binding_update_v1();
CREATE TRIGGER oauth_binding_delete_v1 BEFORE DELETE ON civilization_auth.oauth_binding FOR EACH ROW EXECUTE FUNCTION civilization_auth.reject_mutation();
CREATE TRIGGER oauth_binding_truncate_v1 BEFORE TRUNCATE ON civilization_auth.oauth_binding FOR EACH STATEMENT EXECUTE FUNCTION civilization_auth.reject_mutation();
CREATE FUNCTION civilization_auth.cascade_oauth_binding_revocation_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v_corr uuid;
BEGIN
 SELECT r.correlation_id INTO STRICT v_corr FROM civilization_auth.oauth_binding_revocation_v1 r WHERE r.binding_id=NEW.binding_id AND r.revoked_at=NEW.revoked_at;
 WITH changed AS (UPDATE civilization_auth.session s SET revoked_at=NEW.revoked_at WHERE s.oauth_binding_id=NEW.binding_id AND s.account_id=NEW.account_id AND s.revoked_at IS NULL RETURNING s.session_id,s.account_id)
 INSERT INTO civilization_auth.auth_audit_event(account_id,session_id,event_type,correlation_id) SELECT account_id,session_id,'session_revoked',v_corr FROM changed;
 INSERT INTO civilization_auth.auth_audit_event(account_id,event_type,correlation_id) VALUES(NEW.account_id,'provider_revoked',v_corr);
 RETURN NEW;
END $f$;
CREATE TRIGGER oauth_binding_cascade_v1 AFTER UPDATE ON civilization_auth.oauth_binding FOR EACH ROW EXECUTE FUNCTION civilization_auth.cascade_oauth_binding_revocation_v1();
CREATE FUNCTION civilization_auth.guard_oauth_session_insert_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog,pg_temp AS $f$
BEGIN
 IF NEW.login_method='civilization' THEN RETURN NEW; END IF;
 PERFORM 1 FROM civilization_auth.account a WHERE a.account_id=NEW.account_id AND a.account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM civilization_auth.oauth_binding b JOIN civilization_auth.oauth_binding_approval_v1 p ON p.binding_id=b.binding_id WHERE b.binding_id=NEW.oauth_binding_id AND b.account_id=NEW.account_id AND b.provider_code=NEW.login_method AND b.binding_status='active' AND b.revoked_at IS NULL) THEN RAISE EXCEPTION 'OAUTH_SESSION_BINDING_DENIED' USING ERRCODE='42501'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER oauth_session_insert_guard_v1 BEFORE INSERT ON civilization_auth.session FOR EACH ROW EXECUTE FUNCTION civilization_auth.guard_oauth_session_insert_v1();
CREATE FUNCTION civilization_auth.guard_oauth_session_provenance_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.oauth_binding_id IS DISTINCT FROM OLD.oauth_binding_id THEN RAISE EXCEPTION 'OAUTH_SESSION_PROVENANCE_IMMUTABLE' USING ERRCODE='42501'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER oauth_session_provenance_guard_v1 BEFORE UPDATE ON civilization_auth.session FOR EACH ROW EXECUTE FUNCTION civilization_auth.guard_oauth_session_provenance_v1();
-- Owner-only. An externally reviewed mapping evidence hash is required. No email/short-hash match, no account creation.
CREATE FUNCTION civilization_auth.approve_oauth_binding_v1(p_account uuid,p_cid text,p_provider text,p_subject_hash text,p_evidence text,p_corr uuid) RETURNS uuid
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE b civilization_auth.oauth_binding%ROWTYPE;
BEGIN
 IF current_user<>'civilization_auth_owner' OR current_setting('transaction_isolation')<>'read committed' OR p_account IS NULL OR p_cid IS NULL OR p_corr IS NULL OR coalesce(p_provider,'') NOT IN ('google','yahoo') OR coalesce(p_subject_hash,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_evidence,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'OAUTH_MAPPING_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM civilization_auth.account a WHERE a.account_id=p_account AND a.civilization_id=p_cid AND a.account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'OAUTH_MAPPING_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO b FROM civilization_auth.oauth_binding x WHERE x.provider_code=p_provider AND x.provider_subject_hash=p_subject_hash;
 IF NOT FOUND THEN
  INSERT INTO civilization_auth.oauth_binding(provider_code,provider_subject_hash,account_id) VALUES(p_provider,p_subject_hash,p_account) RETURNING * INTO b;
 END IF;
 IF b.account_id IS DISTINCT FROM p_account OR b.binding_status<>'active' OR b.revoked_at IS NOT NULL THEN RAISE EXCEPTION 'OAUTH_MAPPING_DENIED' USING ERRCODE='42501'; END IF;
 INSERT INTO civilization_auth.oauth_binding_approval_v1(binding_id,evidence_sha256,correlation_id) VALUES(b.binding_id,p_evidence,p_corr);
 INSERT INTO civilization_auth.auth_audit_event(account_id,event_type,correlation_id) VALUES(p_account,'provider_bound',p_corr);
 RETURN b.binding_id;
END $f$;
-- Only an independently authorized provider verifier service may receive this role.
-- proof digest and verified_at are trusted server evidence, not a browser claim.
CREATE FUNCTION civilization_auth.rotate_oauth_session_v1(p_provider text,p_subject_hash text,p_proof text,p_verified_at timestamptz,p_token_hash text,p_ttl integer,p_corr uuid,p_previous_token_hash text) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE b civilization_auth.oauth_binding%ROWTYPE; a_id uuid; sid uuid; v_now timestamptz;
BEGIN
 IF current_setting('transaction_isolation')<>'read committed' OR coalesce(p_provider,'') NOT IN ('google','yahoo') OR coalesce(p_subject_hash,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_proof,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_token_hash,'') !~ '^[0-9a-f]{64}$' OR p_verified_at IS NULL OR NOT isfinite(p_verified_at) OR p_ttl IS NULL OR p_ttl NOT BETWEEN 60 AND 86400 OR p_corr IS NULL OR (p_previous_token_hash IS NOT NULL AND (p_previous_token_hash !~ '^[0-9a-f]{64}$' OR p_previous_token_hash=p_token_hash)) THEN RAISE EXCEPTION 'OAUTH_SESSION_DENIED' USING ERRCODE='42501'; END IF;
 SELECT x.account_id INTO a_id FROM civilization_auth.oauth_binding x WHERE x.provider_code=p_provider AND x.provider_subject_hash=p_subject_hash;
 IF NOT FOUND THEN RAISE EXCEPTION 'OAUTH_SESSION_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM 1 FROM civilization_auth.account a WHERE a.account_id=a_id AND a.account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'OAUTH_SESSION_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO b FROM civilization_auth.oauth_binding x WHERE x.provider_code=p_provider AND x.provider_subject_hash=p_subject_hash AND x.account_id=a_id AND x.binding_status='active' AND x.revoked_at IS NULL;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM civilization_auth.oauth_binding_approval_v1 x WHERE x.binding_id=b.binding_id) THEN RAISE EXCEPTION 'OAUTH_SESSION_DENIED' USING ERRCODE='42501'; END IF;
 v_now:=clock_timestamp();
 IF p_verified_at>v_now OR p_verified_at<v_now-interval '120 seconds' THEN RAISE EXCEPTION 'OAUTH_SESSION_DENIED' USING ERRCODE='42501'; END IF;
 INSERT INTO civilization_auth.session(account_id,token_hash,login_method,issued_at,expires_at,oauth_binding_id) VALUES(a_id,p_token_hash,p_provider,v_now,v_now+p_ttl*interval '1 second',b.binding_id) RETURNING session_id INTO sid;
 INSERT INTO civilization_auth.oauth_login_proof_v1(proof_sha256,binding_id,session_id,correlation_id,verified_at) VALUES(p_proof,b.binding_id,sid,p_corr,p_verified_at);
 INSERT INTO civilization_auth.auth_audit_event(account_id,session_id,event_type,correlation_id) VALUES(a_id,sid,'login_succeeded',p_corr),(a_id,sid,'session_issued',p_corr);
 IF p_previous_token_hash IS NOT NULL THEN
  IF NOT civilization_auth.revoke_session(p_previous_token_hash,p_corr) THEN
   IF EXISTS(SELECT 1 FROM civilization_auth.session s WHERE s.token_hash=p_previous_token_hash AND s.expires_at>clock_timestamp() AND s.revoked_at IS NOT NULL) THEN RAISE EXCEPTION 'OAUTH_SESSION_REPLACED' USING ERRCODE='42501'; END IF;
  END IF;
 END IF;
 RETURN sid;
END $f$;
-- Owner-only irrevocable revocation; existing resolve/handoff/Persona paths see revoked sessions.
CREATE FUNCTION civilization_auth.revoke_oauth_binding_v1(p_binding uuid,p_account uuid,p_evidence text,p_corr uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v_now timestamptz;
BEGIN
 IF current_user<>'civilization_auth_owner' OR current_setting('transaction_isolation')<>'read committed' OR p_binding IS NULL OR p_account IS NULL OR p_corr IS NULL OR coalesce(p_evidence,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'OAUTH_REVOCATION_DENIED' USING ERRCODE='42501'; END IF;
 -- Account lock first, same order as issuance and existing handoff/Persona locks.
 PERFORM civilization_auth.lock_oauth_revocation_account_v1(p_account);
 IF NOT EXISTS(SELECT 1 FROM civilization_auth.oauth_binding b WHERE b.binding_id=p_binding AND b.account_id=p_account AND b.binding_status='active' AND b.revoked_at IS NULL) THEN RETURN false; END IF;
 v_now:=clock_timestamp();
 INSERT INTO civilization_auth.oauth_binding_revocation_v1(binding_id,evidence_sha256,correlation_id,revoked_at) VALUES(p_binding,p_evidence,p_corr,v_now);
 UPDATE civilization_auth.oauth_binding b SET binding_status='revoked',revoked_at=v_now WHERE b.binding_id=p_binding AND b.account_id=p_account AND b.binding_status='active' AND b.revoked_at IS NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'OAUTH_REVOCATION_RACE' USING ERRCODE='42501'; END IF;
 RETURN true;
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.lock_oauth_revocation_account_v1(uuid),civilization_auth.guard_oauth_binding_update_v1(),civilization_auth.cascade_oauth_binding_revocation_v1(),civilization_auth.guard_oauth_session_insert_v1(),civilization_auth.guard_oauth_session_provenance_v1(),civilization_auth.approve_oauth_binding_v1(uuid,text,text,text,text,uuid),civilization_auth.rotate_oauth_session_v1(text,text,text,timestamptz,text,integer,uuid,text),civilization_auth.revoke_oauth_binding_v1(uuid,uuid,text,uuid) FROM PUBLIC,civilization_auth_runtime,civilization_auth_oauth_issuer_v1;
GRANT USAGE ON SCHEMA civilization_auth TO civilization_auth_oauth_issuer_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.rotate_oauth_session_v1(text,text,text,timestamptz,text,integer,uuid,text) TO civilization_auth_oauth_issuer_v1;
DO $acl$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) x WHERE c.oid IN ('civilization_auth.oauth_binding_approval_v1'::regclass,'civilization_auth.oauth_binding_revocation_v1'::regclass,'civilization_auth.oauth_login_proof_v1'::regclass) AND x.grantee<>c.relowner)
 OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='civilization_auth'::regnamespace AND c.relkind IN ('r','p','v','m','f') AND (has_table_privilege('civilization_auth_oauth_issuer_v1',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege('civilization_auth_oauth_issuer_v1',c.oid,'SELECT,INSERT,UPDATE,REFERENCES')))
 OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='civilization_auth'::regnamespace AND has_function_privilege('civilization_auth_oauth_issuer_v1',p.oid,'EXECUTE') AND p.oid<>'civilization_auth.rotate_oauth_session_v1(text,text,text,timestamptz,text,integer,uuid,text)'::regprocedure)
 OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.pronamespace='civilization_auth'::regnamespace AND p.proname IN ('lock_oauth_revocation_account_v1','guard_oauth_binding_update_v1','cascade_oauth_binding_revocation_v1','guard_oauth_session_insert_v1','guard_oauth_session_provenance_v1','approve_oauth_binding_v1','rotate_oauth_session_v1','revoke_oauth_binding_v1') AND x.grantee<>p.proowner AND NOT(p.proname='rotate_oauth_session_v1' AND x.grantee='civilization_auth_oauth_issuer_v1'::regrole AND NOT x.is_grantable)) THEN RAISE EXCEPTION 'OAUTH_ACL_DENIED' USING ERRCODE='42501'; END IF;
END $acl$;
COMMIT;
