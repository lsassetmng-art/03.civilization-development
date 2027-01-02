-- D1 canonical storage candidate. Separate production GO required.
-- No runtime grants. External Persona proof verification is NOT performed here.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF current_user <> 'civilization_auth_owner'
 OR current_setting('civilization.auth_persona_binding_approved',true) IS DISTINCT FROM 'yes'
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
 THEN RAISE EXCEPTION 'D1_INSTALL_DENIED'; END IF;
 IF to_regprocedure('civilization_auth.resolve_os_handoff_session_v2(text,text)') IS NULL
 OR to_regprocedure('civilization_auth.rotate_password_session(uuid,uuid,text,integer,uuid,text)') IS NULL
 OR to_regprocedure('civilization_auth.reject_mutation()') IS NULL
 THEN RAISE EXCEPTION 'D1_AUTH_BASELINE_REQUIRED'; END IF;
END $gate$;
CREATE TABLE civilization_auth.persona_identity_binding (
 binding_id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 account_id uuid NOT NULL UNIQUE,
 civilization_id text COLLATE "C" NOT NULL UNIQUE,
 persona_user_id uuid NOT NULL UNIQUE,
 source_session_id uuid NOT NULL,
 persona_session_id uuid NOT NULL,
 verification_ref uuid NOT NULL UNIQUE,
 verification_sha256 text COLLATE "C" NOT NULL UNIQUE CHECK(verification_sha256 ~ '^[0-9a-f]{64}$'),
 request_id uuid NOT NULL UNIQUE,
 linked_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 FOREIGN KEY(account_id,civilization_id) REFERENCES civilization_auth.account(account_id,civilization_id),
 FOREIGN KEY(source_session_id,account_id) REFERENCES civilization_auth.session(session_id,account_id)
);
CREATE TABLE civilization_auth.persona_identity_binding_revocation (
 binding_id uuid PRIMARY KEY REFERENCES civilization_auth.persona_identity_binding(binding_id),
 actor_account_id uuid NOT NULL,
 actor_session_id uuid NOT NULL,
 request_id uuid NOT NULL UNIQUE,
 revoked_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 FOREIGN KEY(actor_session_id,actor_account_id) REFERENCES civilization_auth.session(session_id,account_id)
);
DO $policy$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['persona_identity_binding','persona_identity_binding_revocation'] LOOP
  EXECUTE format('ALTER TABLE civilization_auth.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE civilization_auth.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('REVOKE ALL ON civilization_auth.%I FROM PUBLIC,civilization_auth_runtime',t);
  EXECUTE format('CREATE POLICY owner_read ON civilization_auth.%I FOR SELECT TO civilization_auth_owner USING(true)',t);
  EXECUTE format('CREATE POLICY owner_insert ON civilization_auth.%I FOR INSERT TO civilization_auth_owner WITH CHECK(true)',t);
  EXECUTE format('CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON civilization_auth.%I FOR EACH ROW EXECUTE FUNCTION civilization_auth.reject_mutation()',t);
  EXECUTE format('CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON civilization_auth.%I FOR EACH STATEMENT EXECUTE FUNCTION civilization_auth.reject_mutation()',t);
 END LOOP;
END $policy$;
-- Account lock serializes linking, lookup and self-revocation for a subject.
CREATE FUNCTION civilization_auth.lock_persona_binding_subject_v1(p_code_hash text)
RETURNS TABLE(aid uuid,cid text,sid uuid) LANGUAGE plpgsql VOLATILE SECURITY INVOKER
SET search_path=pg_catalog AS $body$
DECLARE a uuid; s uuid; c text; e timestamptz;
BEGIN
 IF current_user<>'civilization_auth_owner' OR current_setting('transaction_isolation')<>'read committed'
 OR coalesce(p_code_hash,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'D1_SUBJECT_DENIED' USING ERRCODE='42501'; END IF;
 SELECT x.account_id,x.session_id INTO a,s FROM civilization_auth.os_handoff h JOIN civilization_auth.session x ON x.session_id=h.source_session_id
 WHERE h.code_hash=p_code_hash AND h.audience_os_code='persona' AND h.consumed_at IS NOT NULL;
 IF NOT FOUND THEN RAISE EXCEPTION 'D1_SUBJECT_DENIED' USING ERRCODE='42501'; END IF;
 SELECT x.civilization_id INTO c FROM civilization_auth.account x WHERE x.account_id=a AND x.account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'D1_SUBJECT_DENIED' USING ERRCODE='42501'; END IF;
 SELECT x.expires_at INTO e FROM civilization_auth.session x WHERE x.session_id=s AND x.account_id=a AND x.revoked_at IS NULL FOR SHARE;
 IF NOT FOUND OR NOT isfinite(e) OR e<=clock_timestamp() THEN RAISE EXCEPTION 'D1_SUBJECT_DENIED' USING ERRCODE='42501'; END IF;
 RETURN QUERY SELECT a,c,s;
END $body$;
-- Internal persistence only: caller must already have verified the Persona proof.
-- No privilege is granted to a login or runtime role by this migration.
CREATE FUNCTION civilization_auth.record_verified_persona_binding_v1(p_code text,p_user uuid,p_session uuid,p_ref uuid,p_digest text,p_request uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $body$
DECLARE s record; b civilization_auth.persona_identity_binding%ROWTYPE;
BEGIN
 IF p_user IS NULL OR p_session IS NULL OR p_ref IS NULL OR p_request IS NULL OR coalesce(p_digest,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'D1_INPUT_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO STRICT s FROM civilization_auth.lock_persona_binding_subject_v1(p_code);
 INSERT INTO civilization_auth.persona_identity_binding(account_id,civilization_id,persona_user_id,source_session_id,persona_session_id,verification_ref,verification_sha256,request_id)
 VALUES(s.aid,s.cid,p_user,s.sid,p_session,p_ref,p_digest,p_request) ON CONFLICT DO NOTHING;
 SELECT * INTO b FROM civilization_auth.persona_identity_binding WHERE request_id=p_request;
 IF NOT FOUND OR b.account_id IS DISTINCT FROM s.aid OR b.civilization_id IS DISTINCT FROM s.cid OR b.persona_user_id IS DISTINCT FROM p_user OR b.source_session_id IS DISTINCT FROM s.sid OR b.persona_session_id IS DISTINCT FROM p_session OR b.verification_ref IS DISTINCT FROM p_ref OR b.verification_sha256 IS DISTINCT FROM p_digest
 OR EXISTS(SELECT 1 FROM civilization_auth.persona_identity_binding_revocation r WHERE r.binding_id=b.binding_id)
 THEN RAISE EXCEPTION 'D1_BINDING_DENIED' USING ERRCODE='42501'; END IF;
 RETURN b.binding_id;
END $body$;
CREATE FUNCTION civilization_auth.resolve_persona_binding_v1(p_code text,p_user uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $body$
DECLARE s record; b uuid;
BEGIN
 SELECT * INTO STRICT s FROM civilization_auth.lock_persona_binding_subject_v1(p_code);
 SELECT x.binding_id INTO b FROM civilization_auth.persona_identity_binding x WHERE x.account_id=s.aid AND x.civilization_id=s.cid AND x.persona_user_id=p_user AND NOT EXISTS(SELECT 1 FROM civilization_auth.persona_identity_binding_revocation r WHERE r.binding_id=x.binding_id);
 IF NOT FOUND THEN RAISE EXCEPTION 'D1_BINDING_DENIED' USING ERRCODE='42501'; END IF;
 RETURN b;
END $body$;
CREATE FUNCTION civilization_auth.revoke_own_persona_binding_v1(p_code text,p_user uuid,p_request uuid)
RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $body$
DECLARE s record; b uuid; r civilization_auth.persona_identity_binding_revocation%ROWTYPE;
BEGIN
 IF p_request IS NULL THEN RAISE EXCEPTION 'D1_INPUT_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO STRICT s FROM civilization_auth.lock_persona_binding_subject_v1(p_code);
 SELECT x.binding_id INTO b FROM civilization_auth.persona_identity_binding x WHERE x.account_id=s.aid AND x.civilization_id=s.cid AND x.persona_user_id=p_user;
 IF NOT FOUND THEN RAISE EXCEPTION 'D1_BINDING_DENIED' USING ERRCODE='42501'; END IF;
 INSERT INTO civilization_auth.persona_identity_binding_revocation(binding_id,actor_account_id,actor_session_id,request_id) VALUES(b,s.aid,s.sid,p_request) ON CONFLICT DO NOTHING;
 SELECT * INTO r FROM civilization_auth.persona_identity_binding_revocation WHERE binding_id=b;
 IF NOT FOUND OR r.actor_account_id IS DISTINCT FROM s.aid OR r.actor_session_id IS DISTINCT FROM s.sid OR r.request_id IS DISTINCT FROM p_request THEN RAISE EXCEPTION 'D1_REVOCATION_DENIED' USING ERRCODE='42501'; END IF;
 RETURN b;
END $body$;
REVOKE ALL ON FUNCTION civilization_auth.lock_persona_binding_subject_v1(text),civilization_auth.record_verified_persona_binding_v1(text,uuid,uuid,uuid,text,uuid),civilization_auth.resolve_persona_binding_v1(text,uuid),civilization_auth.revoke_own_persona_binding_v1(text,uuid,uuid) FROM PUBLIC,civilization_auth_runtime;
DO $acl$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid IN('civilization_auth.persona_identity_binding'::regclass,'civilization_auth.persona_identity_binding_revocation'::regclass) AND a.grantee<>c.relowner)
 OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN('civilization_auth.lock_persona_binding_subject_v1(text)'::regprocedure,'civilization_auth.record_verified_persona_binding_v1(text,uuid,uuid,uuid,text,uuid)'::regprocedure,'civilization_auth.resolve_persona_binding_v1(text,uuid)'::regprocedure,'civilization_auth.revoke_own_persona_binding_v1(text,uuid,uuid)'::regprocedure) AND a.grantee<>p.proowner)
 THEN RAISE EXCEPTION 'D1_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
