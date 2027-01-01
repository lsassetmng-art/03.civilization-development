-- Permanent account-wide delivery fence; coordinated cutover only, no legacy inference.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF NOT (SELECT rolsuper FROM pg_roles WHERE rolname=current_user) OR current_setting('civilization.auth_account_fence_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'ACCOUNT_FENCE_INSTALL_DENIED' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM pg_roles r WHERE rolname IN ('civilization_auth_account_ack_v1','civilization_auth_account_recovery_v1') AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member=r.oid OR m.roleid=r.oid))<>2 THEN RAISE EXCEPTION 'ACCOUNT_FENCE_ROLE_DENIED'; END IF;
 IF to_regclass('civilization_auth.account_delivery_v1') IS NOT NULL THEN RAISE EXCEPTION 'ACCOUNT_FENCE_ALREADY_INSTALLED'; END IF;
 LOCK TABLE civilization_auth_coord.browser_v1 IN ACCESS EXCLUSIVE MODE;
 LOCK TABLE civilization_auth.account IN ACCESS EXCLUSIVE MODE;
 LOCK TABLE civilization_auth.session IN ACCESS EXCLUSIVE MODE;
 LOCK TABLE civilization_auth.atomic_receipt_v1 IN ACCESS EXCLUSIVE MODE;
 IF EXISTS(SELECT 1 FROM civilization_auth.atomic_receipt_v1) OR EXISTS(SELECT 1 FROM civilization_auth.session WHERE revoked_at IS NULL AND expires_at>clock_timestamp()) THEN RAISE EXCEPTION 'ACCOUNT_FENCE_LEGACY_DENIED'; END IF;
 IF (SELECT count(*) FROM pg_proc p JOIN (VALUES
 ('civilization_auth.atomic_password_v1(text,text,uuid,uuid,text,integer,uuid)','civilization_auth_owner','593177bea9668a8863d271e36fc46380'),
 ('civilization_auth.atomic_oauth_v1(text,text,text,text,text,timestamptz,text,integer,uuid)','civilization_auth_owner','2ecbee87a9ccc0c2dbc4326b4ad2cc82'),
 ('civilization_auth.atomic_signup_v1(text,text,text,text,text,text,jsonb,text,text,bigint,uuid)','civilization_auth_owner','68ea934f8bdd519509cacac70d451c90'),
 ('civilization_auth.atomic_recover_v1(text,text,uuid)','civilization_auth_owner','807a50ee431ea907eada634e5fb77b89'),
 ('civilization_auth_coord.atomic_lock_v1(text,text,text,boolean)','civilization_auth_coord_owner','c02a8df9cb0c9245ce37ba8dd995c6b3'),
 ('civilization_auth.atomic_logout_v1(text,uuid)','civilization_auth_owner','fc4cc8c506a21966646f4f70548220a2')
 ) e(sig,owner_name,pin) ON p.oid=to_regprocedure(e.sig) WHERE p.proowner=to_regrole(e.owner_name) AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(p.prosrc)=e.pin)<>6 THEN RAISE EXCEPTION 'ACCOUNT_FENCE_BASELINE_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid=to_regprocedure('civilization_auth.atomic_recover_v1(text,text,uuid)') AND a.grantee<>p.proowner AND NOT(a.grantee='civilization_auth_atomic_recovery_v1'::regrole AND NOT a.is_grantable)) OR NOT has_function_privilege('civilization_auth_atomic_recovery_v1','civilization_auth.atomic_recover_v1(text,text,uuid)','EXECUTE') THEN RAISE EXCEPTION 'ACCOUNT_FENCE_RECOVERY_ACL_DENIED'; END IF;
END $gate$;
SET LOCAL ROLE civilization_auth_owner;
CREATE TABLE civilization_auth.account_delivery_v1 (
 attempt text COLLATE "C" PRIMARY KEY REFERENCES civilization_auth.atomic_receipt_v1(attempt),
 account_id uuid NOT NULL REFERENCES civilization_auth.account(account_id),
 session_id uuid NOT NULL UNIQUE REFERENCES civilization_auth.session(session_id),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
CREATE INDEX account_delivery_account_v1 ON civilization_auth.account_delivery_v1(account_id);
CREATE TABLE civilization_auth.account_delivery_resolution_v1 (
 attempt text COLLATE "C" PRIMARY KEY REFERENCES civilization_auth.account_delivery_v1(attempt),
 disposition text NOT NULL CHECK(disposition IN ('received','recovered')),
 correlation_id uuid NOT NULL UNIQUE,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
DO $pol$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['account_delivery_v1','account_delivery_resolution_v1'] LOOP
  EXECUTE format('ALTER TABLE civilization_auth.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE civilization_auth.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('CREATE POLICY owner_read ON civilization_auth.%I FOR SELECT TO civilization_auth_owner USING(true)',t);
  EXECUTE format('CREATE POLICY owner_insert ON civilization_auth.%I FOR INSERT TO civilization_auth_owner WITH CHECK(true)',t);
  EXECUTE format('CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON civilization_auth.%I FOR EACH ROW EXECUTE FUNCTION civilization_auth.reject_mutation()',t);
  EXECUTE format('CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON civilization_auth.%I FOR EACH STATEMENT EXECUTE FUNCTION civilization_auth.reject_mutation()',t);
  EXECUTE format('REVOKE ALL ON civilization_auth.%I FROM PUBLIC,civilization_auth_runtime,civilization_auth_account_ack_v1,civilization_auth_account_recovery_v1,civilization_auth_atomic_password_v1,civilization_auth_atomic_oauth_v1,civilization_auth_atomic_signup_v1,civilization_auth_atomic_recovery_v1',t);
 END LOOP;
END $pol$;
-- The original issuance functions hold epoch -> account. Any exception here rolls back their entire issuance, receipt and audit.
CREATE FUNCTION civilization_auth.capture_account_delivery_v1() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE aid uuid;
BEGIN
 IF NEW.kind NOT IN ('password','oauth') THEN RETURN NEW; END IF;
 IF current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'ACCOUNT_FENCE_ISOLATION' USING ERRCODE='42501'; END IF;
 SELECT account_id INTO STRICT aid FROM civilization_auth.session WHERE session_id=NEW.session_id AND token_hash=NEW.session_hash;
 PERFORM 1 FROM civilization_auth.account WHERE account_id=aid AND account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'ACCOUNT_FENCE_DENIED' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM civilization_auth.account_delivery_v1 d WHERE d.account_id=aid AND NOT EXISTS(SELECT 1 FROM civilization_auth.account_delivery_resolution_v1 x WHERE x.attempt=d.attempt)) THEN RAISE EXCEPTION 'ACCOUNT_FENCE_PENDING' USING ERRCODE='42501'; END IF;
 INSERT INTO civilization_auth.account_delivery_v1(attempt,account_id,session_id) VALUES(NEW.attempt,aid,NEW.session_id);
 RETURN NEW;
END $f$;
CREATE TRIGGER account_delivery_capture_v1 AFTER INSERT ON civilization_auth.atomic_receipt_v1 FOR EACH ROW EXECUTE FUNCTION civilization_auth.capture_account_delivery_v1();
-- Private ACK port. Caller hashes the actual received opaque session cookie, never a browser-supplied hash.
CREATE FUNCTION civilization_auth.ack_account_delivery_v1(p_hash text,p_corr uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r civilization_auth.atomic_receipt_v1%ROWTYPE; aid uuid; locked jsonb; resolution text;
BEGIN
 IF coalesce(p_hash,'') !~ '^[0-9a-f]{64}$' OR p_corr IS NULL OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'ACCOUNT_ACK_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO r FROM civilization_auth.atomic_receipt_v1 WHERE session_hash=p_hash AND kind IN ('password','oauth');
 IF NOT FOUND THEN RETURN false; END IF;
 SELECT account_id INTO STRICT aid FROM civilization_auth.account_delivery_v1 WHERE attempt=r.attempt AND session_id=r.session_id;
 IF NOT EXISTS(SELECT 1 FROM civilization_auth.session WHERE session_id=r.session_id AND token_hash=p_hash AND revoked_at IS NULL AND expires_at>clock_timestamp()) THEN RETURN false; END IF;
 locked:=civilization_auth_coord.atomic_lock_v1(r.epoch,r.attempt,NULL,true);
 IF locked->>'phase' IS DISTINCT FROM 'active' OR locked->>'session_hash' IS DISTINCT FROM p_hash THEN RETURN false; END IF;
 PERFORM 1 FROM civilization_auth.account WHERE account_id=aid AND account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM 1 FROM civilization_auth.session WHERE session_id=r.session_id AND account_id=aid AND token_hash=p_hash AND revoked_at IS NULL AND expires_at>clock_timestamp() FOR NO KEY UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 SELECT disposition INTO resolution FROM civilization_auth.account_delivery_resolution_v1 WHERE attempt=r.attempt;
 IF FOUND THEN RETURN resolution='received'; END IF;
 INSERT INTO civilization_auth.account_delivery_resolution_v1(attempt,disposition,correlation_id) VALUES(r.attempt,'received',p_corr);
 RETURN true;
END $f$;
-- Private recovery authority only. Verified account comes from a freshly authenticated trusted caller, not browser input.
CREATE FUNCTION civilization_auth.recover_account_delivery_v1(p_account uuid,p_corr uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE d civilization_auth.account_delivery_v1%ROWTYPE; r civilization_auth.atomic_receipt_v1%ROWTYPE; was_live boolean;
BEGIN
 IF p_account IS NULL OR p_corr IS NULL OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'ACCOUNT_RECOVERY_DENIED' USING ERRCODE='42501'; END IF;
 SELECT x.* INTO d FROM civilization_auth.account_delivery_v1 x WHERE x.account_id=p_account AND NOT EXISTS(SELECT 1 FROM civilization_auth.account_delivery_resolution_v1 y WHERE y.attempt=x.attempt);
 IF NOT FOUND THEN RETURN false; END IF;
 SELECT * INTO STRICT r FROM civilization_auth.atomic_receipt_v1 WHERE attempt=d.attempt AND session_id=d.session_id;
 SELECT (revoked_at IS NULL AND expires_at>clock_timestamp()) INTO STRICT was_live FROM civilization_auth.session WHERE session_id=d.session_id AND account_id=p_account AND token_hash=r.session_hash;
 -- A live session requires epoch first. An already inactive session needs no epoch mutation; its old epoch may have been purged.
 IF was_live THEN PERFORM civilization_auth_coord.atomic_lock_v1(r.epoch,r.attempt,NULL,true); END IF;
 PERFORM 1 FROM civilization_auth.account WHERE account_id=p_account AND account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM civilization_auth.account_delivery_resolution_v1 WHERE attempt=d.attempt) THEN RETURN false; END IF;
 IF was_live THEN
  IF civilization_auth.atomic_recover_v1(r.epoch,r.attempt,p_corr) IS DISTINCT FROM 'session_inactive' THEN RAISE EXCEPTION 'ACCOUNT_RECOVERY_EVIDENCE_DENIED'; END IF;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM civilization_auth.session WHERE session_id=d.session_id AND account_id=p_account AND token_hash=r.session_hash AND (revoked_at IS NOT NULL OR expires_at<=clock_timestamp())) THEN RAISE EXCEPTION 'ACCOUNT_RECOVERY_INACTIVE_NOT_PROVEN'; END IF;
 INSERT INTO civilization_auth.account_delivery_resolution_v1(attempt,disposition,correlation_id) VALUES(d.attempt,'recovered',p_corr);
 RETURN true;
END $f$;
-- The previous private recovery role can fence an unissued operation or inspect a signup, not revoke a delivered session.
CREATE FUNCTION civilization_auth.recover_unissued_v1(p_epoch text,p_attempt text,p_corr uuid) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
BEGIN
 PERFORM civilization_auth_coord.atomic_lock_v1(p_epoch,p_attempt,NULL,true);
 IF EXISTS(SELECT 1 FROM civilization_auth.atomic_receipt_v1 WHERE attempt=p_attempt AND kind IN ('password','oauth')) THEN RAISE EXCEPTION 'ACCOUNT_RECOVERY_REQUIRED' USING ERRCODE='42501'; END IF;
 RETURN civilization_auth.atomic_recover_v1(p_epoch,p_attempt,p_corr);
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.capture_account_delivery_v1(),civilization_auth.ack_account_delivery_v1(text,uuid),civilization_auth.recover_account_delivery_v1(uuid,uuid),civilization_auth.recover_unissued_v1(text,text,uuid) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth TO civilization_auth_account_ack_v1,civilization_auth_account_recovery_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.ack_account_delivery_v1(text,uuid) TO civilization_auth_account_ack_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.recover_account_delivery_v1(uuid,uuid) TO civilization_auth_account_recovery_v1;
REVOKE EXECUTE ON FUNCTION civilization_auth.atomic_recover_v1(text,text,uuid) FROM civilization_auth_atomic_recovery_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.recover_unissued_v1(text,text,uuid) TO civilization_auth_atomic_recovery_v1;
RESET ROLE;
COMMIT;
