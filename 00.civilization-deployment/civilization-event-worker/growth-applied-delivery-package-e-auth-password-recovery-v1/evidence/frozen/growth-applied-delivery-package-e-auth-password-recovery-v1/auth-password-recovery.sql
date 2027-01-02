-- Password-backed exact recovery; independent approval and consumption. No public routing.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF NOT (SELECT rolsuper FROM pg_roles WHERE rolname=current_user) OR current_setting('civilization.auth_password_recovery_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'PASSWORD_RECOVERY_INSTALL_DENIED'; END IF;
 IF to_regclass('civilization_auth.password_recovery_approval_v3') IS NOT NULL THEN RAISE EXCEPTION 'PASSWORD_RECOVERY_ALREADY_INSTALLED'; END IF;
 IF (SELECT count(*) FROM pg_proc p JOIN (VALUES ('civilization_auth.approve_account_recovery_v2(uuid,text,text,timestamptz)','civilization_auth_owner','1a9991c57387cc3ab3f6b594a32207a8'),('civilization_auth.consume_account_recovery_v2(text,uuid)','civilization_auth_owner','952c6395178e9fddd6434e11f4cb8505'),('civilization_auth_coord.atomic_lock_v1(text,text,text,boolean)','civilization_auth_coord_owner','c02a8df9cb0c9245ce37ba8dd995c6b3'),('civilization_auth.read_password_credential(text)','civilization_auth_owner','6cb9c6bb3d3a2719b509d10deccb676d')) e(sig,owner_name,pin) ON p.oid=to_regprocedure(e.sig) WHERE p.proowner=to_regrole(e.owner_name) AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(p.prosrc)=e.pin)<>4 THEN RAISE EXCEPTION 'PASSWORD_RECOVERY_BASELINE_DENIED'; END IF;
 IF NOT has_function_privilege('civilization_auth_recovery_approval_v2','civilization_auth.approve_account_recovery_v2(uuid,text,text,timestamptz)','EXECUTE') OR NOT has_function_privilege('civilization_auth_account_recovery_v1','civilization_auth.consume_account_recovery_v2(text,uuid)','EXECUTE') THEN RAISE EXCEPTION 'PASSWORD_RECOVERY_ACL_DENIED'; END IF;
 LOCK TABLE civilization_auth.recovery_approval_v2 IN ACCESS EXCLUSIVE MODE;
 LOCK TABLE civilization_auth.recovery_consumption_v2 IN ACCESS EXCLUSIVE MODE;
 IF EXISTS(SELECT 1 FROM civilization_auth.recovery_approval_v2 a WHERE NOT EXISTS(SELECT 1 FROM civilization_auth.recovery_consumption_v2 c WHERE c.approval_hash=a.approval_hash) AND clock_timestamp()<a.verified_at+interval '120 seconds') THEN RAISE EXCEPTION 'PASSWORD_RECOVERY_LEGACY_APPROVAL_PENDING'; END IF;
END $gate$;
SET LOCAL ROLE civilization_auth_owner;
-- SELECT FOR SHARE also needs UPDATE row visibility. This policy grants visibility,
-- not permission to write a new value. Existing owner_read/insert remain intact.
CREATE POLICY recovery_lock_visibility_v3 ON civilization_auth.password_credential FOR UPDATE TO civilization_auth_owner USING(true) WITH CHECK(false);
CREATE TABLE civilization_auth.password_recovery_approval_v3(
 approval_hash text COLLATE "C" PRIMARY KEY CHECK(approval_hash ~ '^[a-f0-9]{64}$'),
 evidence_hash text COLLATE "C" NOT NULL UNIQUE CHECK(evidence_hash ~ '^[a-f0-9]{64}$'),
 account_id uuid NOT NULL REFERENCES civilization_auth.account(account_id),
 credential_id uuid NOT NULL REFERENCES civilization_auth.password_credential(identity_credential_id),
 credential_digest text COLLATE "C" NOT NULL CHECK(credential_digest ~ '^[a-f0-9]{64}$'),
 attempt text COLLATE "C" NOT NULL REFERENCES civilization_auth.atomic_receipt_v1(attempt),
 epoch text COLLATE "C" NOT NULL CHECK(epoch ~ '^[a-f0-9]{64}$'),
 purpose text NOT NULL CHECK(purpose IN ('account','signup')),
 outcome text NOT NULL CHECK(outcome IN ('recover','already_recovered','registered')),
 verified_at timestamptz NOT NULL, approved_at timestamptz NOT NULL,
 CHECK(verified_at<=approved_at AND approved_at<verified_at+interval '120 seconds'),
 CHECK((purpose='signup')=(outcome='registered'))
);
CREATE TABLE civilization_auth.password_recovery_consumption_v3(
 approval_hash text COLLATE "C" PRIMARY KEY REFERENCES civilization_auth.password_recovery_approval_v3(approval_hash),
 correlation_id uuid NOT NULL UNIQUE, recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
DO $pol$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['password_recovery_approval_v3','password_recovery_consumption_v3'] LOOP
  EXECUTE format('ALTER TABLE civilization_auth.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE civilization_auth.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('CREATE POLICY owner_read ON civilization_auth.%I FOR SELECT TO civilization_auth_owner USING(true)',t);
  EXECUTE format('CREATE POLICY owner_insert ON civilization_auth.%I FOR INSERT TO civilization_auth_owner WITH CHECK(true)',t);
  EXECUTE format('CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON civilization_auth.%I FOR EACH ROW EXECUTE FUNCTION civilization_auth.reject_mutation()',t);
  EXECUTE format('CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON civilization_auth.%I FOR EACH STATEMENT EXECUTE FUNCTION civilization_auth.reject_mutation()',t);
  EXECUTE format('REVOKE ALL ON civilization_auth.%I FROM PUBLIC,civilization_auth_runtime,civilization_auth_recovery_approval_v2,civilization_auth_account_recovery_v1',t);
 END LOOP;
END $pol$;
-- Called only with account lock already held. Hash is derived from the exact
-- credential verified by the private proof producer, never from a browser.
CREATE FUNCTION civilization_auth.password_recovery_credential_v3(p_account uuid,p_credential uuid,p_digest text) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE c civilization_auth.password_credential%ROWTYPE;
BEGIN
 SELECT * INTO c FROM civilization_auth.password_credential WHERE identity_credential_id=p_credential AND account_id=p_account FOR SHARE;
 IF NOT FOUND THEN RETURN false; END IF;
 RETURN c.credential_status='active' AND c.effective_from<=clock_timestamp() AND (c.effective_until IS NULL OR c.effective_until>clock_timestamp()) AND encode(sha256(convert_to(c.password_hash,'UTF8')),'hex')=p_digest;
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.password_recovery_credential_v3(uuid,uuid,text) FROM PUBLIC;
CREATE FUNCTION civilization_auth.approve_password_recovery_v3(p_account uuid,p_credential uuid,p_digest text,p_evidence text,p_approval text,p_verified timestamptz,p_purpose text,p_epoch text,p_attempt text) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r civilization_auth.atomic_receipt_v1%ROWTYPE; d civilization_auth.account_delivery_v1%ROWTYPE; n timestamptz; result text; c integer;
BEGIN
 IF p_account IS NULL OR p_credential IS NULL OR coalesce(p_digest,'') !~ '^[a-f0-9]{64}$' OR coalesce(p_evidence,'') !~ '^[a-f0-9]{64}$' OR coalesce(p_approval,'') !~ '^[a-f0-9]{64}$' OR p_verified IS NULL OR NOT isfinite(p_verified) OR coalesce(p_purpose,'') NOT IN ('account','signup') OR (p_epoch IS NULL)<>(p_attempt IS NULL) OR (p_purpose='signup' AND p_epoch IS NULL) OR (p_epoch IS NOT NULL AND (p_epoch !~ '^[a-f0-9]{64}$' OR p_attempt !~ '^[a-f0-9]{64}$')) OR current_setting('transaction_isolation')<>'read committed' THEN RETURN false; END IF;
 PERFORM 1 FROM civilization_auth.account WHERE account_id=p_account AND account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND OR NOT civilization_auth.password_recovery_credential_v3(p_account,p_credential,p_digest) THEN RETURN false; END IF;
 n:=clock_timestamp(); IF p_verified>n OR n>=p_verified+interval '120 seconds' THEN RETURN false; END IF;
 IF p_purpose='signup' THEN
  SELECT * INTO r FROM civilization_auth.atomic_receipt_v1 WHERE epoch=p_epoch AND attempt=p_attempt AND kind='signup' AND account_id=p_account;
  IF NOT FOUND OR r.recorded_at>p_verified THEN RETURN false; END IF;
  result:='registered';
 ELSE
  IF p_attempt IS NULL THEN
   SELECT x.* INTO d FROM civilization_auth.account_delivery_v1 x WHERE x.account_id=p_account AND NOT EXISTS(SELECT 1 FROM civilization_auth.account_delivery_resolution_v1 y WHERE y.attempt=x.attempt);
  ELSE
   SELECT * INTO d FROM civilization_auth.account_delivery_v1 WHERE account_id=p_account AND attempt=p_attempt;
  END IF;
  IF NOT FOUND OR d.created_at>p_verified THEN RETURN false; END IF;
  SELECT * INTO STRICT r FROM civilization_auth.atomic_receipt_v1 WHERE attempt=d.attempt AND session_id=d.session_id;
  IF p_epoch IS NOT NULL AND r.epoch<>p_epoch THEN RETURN false; END IF;
  IF EXISTS(SELECT 1 FROM civilization_auth.account_delivery_resolution_v1 WHERE attempt=d.attempt AND disposition='recovered') THEN result:='already_recovered';
  ELSIF EXISTS(SELECT 1 FROM civilization_auth.account_delivery_resolution_v1 WHERE attempt=d.attempt) THEN RETURN false;
  ELSE result:='recover'; END IF;
 END IF;
 INSERT INTO civilization_auth.password_recovery_approval_v3 VALUES(p_approval,p_evidence,p_account,p_credential,p_digest,r.attempt,r.epoch,p_purpose,result,p_verified,n) ON CONFLICT DO NOTHING;
 GET DIAGNOSTICS c=ROW_COUNT; IF c<>1 THEN RETURN false; END IF;
 IF result='recover' THEN
  -- Complete the volatile write before starting a new SQL snapshot for the read.
  IF civilization_auth.approve_account_recovery_v2(p_account,p_evidence,p_approval,p_verified) IS DISTINCT FROM true THEN RAISE EXCEPTION 'PASSWORD_RECOVERY_APPROVAL_DENIED'; END IF;
  IF NOT EXISTS(SELECT 1 FROM civilization_auth.recovery_approval_v2 WHERE approval_hash=p_approval AND evidence_hash=p_evidence AND account_id=p_account AND attempt=r.attempt AND verified_at=p_verified) THEN RAISE EXCEPTION 'PASSWORD_RECOVERY_TARGET_DENIED'; END IF;
 END IF;
 RETURN true;
END $f$;
CREATE FUNCTION civilization_auth.consume_password_recovery_v3(p_approval text,p_corr uuid) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE a civilization_auth.password_recovery_approval_v3%ROWTYPE; r civilization_auth.atomic_receipt_v1%ROWTYPE; d civilization_auth.account_delivery_v1%ROWTYPE; live boolean; result text;
BEGIN
 IF coalesce(p_approval,'') !~ '^[a-f0-9]{64}$' OR p_corr IS NULL OR current_setting('transaction_isolation')<>'read committed' THEN RETURN 'denied'; END IF;
 PERFORM pg_advisory_xact_lock(hashtextextended('civilization-recovery-v2:'||p_approval,0));
 SELECT * INTO a FROM civilization_auth.password_recovery_approval_v3 WHERE approval_hash=p_approval;
 IF NOT FOUND OR clock_timestamp()>=a.verified_at+interval '120 seconds' OR EXISTS(SELECT 1 FROM civilization_auth.password_recovery_consumption_v3 WHERE approval_hash=p_approval) THEN RETURN 'denied'; END IF;
 SELECT * INTO STRICT r FROM civilization_auth.atomic_receipt_v1 WHERE attempt=a.attempt AND epoch=a.epoch;
 IF a.outcome='recover' THEN
  SELECT * INTO STRICT d FROM civilization_auth.account_delivery_v1 WHERE attempt=a.attempt AND account_id=a.account_id;
  SELECT (revoked_at IS NULL AND expires_at>clock_timestamp()) INTO STRICT live FROM civilization_auth.session WHERE session_id=d.session_id AND account_id=a.account_id AND token_hash=r.session_hash;
  IF live THEN PERFORM civilization_auth_coord.atomic_lock_v1(r.epoch,r.attempt,NULL,true); END IF;
 END IF;
 PERFORM 1 FROM civilization_auth.account WHERE account_id=a.account_id AND account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND OR clock_timestamp()>=a.verified_at+interval '120 seconds' OR NOT civilization_auth.password_recovery_credential_v3(a.account_id,a.credential_id,a.credential_digest) THEN RETURN 'denied'; END IF;
 IF a.outcome='recover' THEN
  IF NOT civilization_auth.consume_account_recovery_v2(p_approval,p_corr) THEN RETURN 'denied'; END IF;
  result:='recovered';
 ELSIF a.outcome='already_recovered' THEN
  IF NOT EXISTS(SELECT 1 FROM civilization_auth.account_delivery_resolution_v1 WHERE attempt=a.attempt AND disposition='recovered') THEN RETURN 'denied'; END IF;
  result:='recovered';
 ELSE
  IF r.kind<>'signup' OR r.account_id IS DISTINCT FROM a.account_id THEN RETURN 'denied'; END IF;
  result:='registered';
 END IF;
 INSERT INTO civilization_auth.password_recovery_consumption_v3(approval_hash,correlation_id) VALUES(p_approval,p_corr);
 RETURN result;
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.approve_password_recovery_v3(uuid,uuid,text,text,text,timestamptz,text,text,text),civilization_auth.consume_password_recovery_v3(text,uuid) FROM PUBLIC;
REVOKE EXECUTE ON FUNCTION civilization_auth.approve_account_recovery_v2(uuid,text,text,timestamptz) FROM civilization_auth_recovery_approval_v2;
REVOKE EXECUTE ON FUNCTION civilization_auth.consume_account_recovery_v2(text,uuid) FROM civilization_auth_account_recovery_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.approve_password_recovery_v3(uuid,uuid,text,text,text,timestamptz,text,text,text) TO civilization_auth_recovery_approval_v2;
GRANT EXECUTE ON FUNCTION civilization_auth.consume_password_recovery_v3(text,uuid) TO civilization_auth_account_recovery_v1;
RESET ROLE;
COMMIT;
