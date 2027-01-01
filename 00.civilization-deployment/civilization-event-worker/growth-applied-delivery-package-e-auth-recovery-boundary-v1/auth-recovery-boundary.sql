-- Successor boundary. Do not apply to production without a separately approved cutover.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF NOT (SELECT rolsuper FROM pg_roles WHERE rolname=current_user) OR current_setting('civilization.auth_recovery_boundary_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'RECOVERY_BOUNDARY_INSTALL_DENIED'; END IF;
 IF (SELECT count(*) FROM pg_roles r WHERE rolname IN ('civilization_auth_epoch_status_v1','civilization_auth_recovery_approval_v2') AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member=r.oid OR m.roleid=r.oid))<>2 THEN RAISE EXCEPTION 'RECOVERY_BOUNDARY_ROLE_DENIED'; END IF;
 IF to_regclass('civilization_auth.recovery_approval_v2') IS NOT NULL OR to_regprocedure('civilization_auth_coord.browser_status_v1(text)') IS NOT NULL THEN RAISE EXCEPTION 'RECOVERY_BOUNDARY_ALREADY_INSTALLED'; END IF;
 IF (SELECT count(*) FROM pg_proc p JOIN (VALUES ('civilization_auth.recover_account_delivery_v1(uuid,uuid)','civilization_auth_owner','f250a0c39b1fe813223caccbfebcc839'),('civilization_auth.ack_account_delivery_v1(text,uuid)','civilization_auth_owner','012a28a497ac25bae7e0e57be06e0f3f'),('civilization_auth.atomic_recover_v1(text,text,uuid)','civilization_auth_owner','807a50ee431ea907eada634e5fb77b89'),('civilization_auth_coord.atomic_lock_v1(text,text,text,boolean)','civilization_auth_coord_owner','c02a8df9cb0c9245ce37ba8dd995c6b3'),('civilization_auth_coord.consume_epoch_v1(text,text,text,text)','civilization_auth_coord_owner','a4ef640ea77cda9d826a4222ec70848e')) e(sig,owner_name,pin) ON p.oid=to_regprocedure(e.sig) WHERE p.proowner=to_regrole(e.owner_name) AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(p.prosrc)=e.pin)<>5 THEN RAISE EXCEPTION 'RECOVERY_BOUNDARY_BASELINE_DENIED'; END IF;
 IF NOT has_function_privilege('civilization_auth_account_recovery_v1','civilization_auth.recover_account_delivery_v1(uuid,uuid)','EXECUTE') THEN RAISE EXCEPTION 'RECOVERY_BOUNDARY_ACL_DENIED'; END IF;
END $gate$;
SET LOCAL ROLE civilization_auth_coord_owner;
-- No identities, tokens, attempts or raw phase are exposed to the screen.
CREATE FUNCTION civilization_auth_coord.browser_status_v1(p_epoch text) RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE b civilization_auth_coord.browser_v1%ROWTYPE; n bigint;
BEGIN
 IF coalesce(p_epoch,'') !~ '^[0-9a-f]{64}$' THEN RETURN 'blocked'; END IF;
 SELECT * INTO b FROM civilization_auth_coord.browser_v1 WHERE epoch=p_epoch;
 IF NOT FOUND THEN RETURN 'blocked'; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF n<b.created OR n>=b.expires OR EXISTS(SELECT 1 FROM civilization_auth_coord.epoch_approval_v1 WHERE predecessor=p_epoch AND consumed IS NOT NULL) THEN RETURN 'blocked'; END IF;
 IF b.phase='ready' AND b.attempt IS NULL AND b.session_hash IS NULL AND (SELECT count(*) FROM civilization_auth_coord.attempt_v1 WHERE epoch=p_epoch)<32 THEN RETURN 'ready'; END IF;
 IF b.phase='retired' AND b.session_hash IS NULL THEN RETURN 'retired'; END IF;
 RETURN 'blocked';
END $f$;
REVOKE ALL ON FUNCTION civilization_auth_coord.browser_status_v1(text) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth_coord TO civilization_auth_epoch_status_v1;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.browser_status_v1(text) TO civilization_auth_epoch_status_v1;
RESET ROLE;
SET LOCAL ROLE civilization_auth_owner;
-- Immutable approval and consumption. Approval requires trusted proof producer, not a browser input.
CREATE TABLE civilization_auth.recovery_approval_v2(
 approval_hash text COLLATE "C" PRIMARY KEY CHECK(approval_hash ~ '^[0-9a-f]{64}$'),
 evidence_hash text COLLATE "C" NOT NULL UNIQUE CHECK(evidence_hash ~ '^[0-9a-f]{64}$'),
 attempt text COLLATE "C" NOT NULL REFERENCES civilization_auth.account_delivery_v1(attempt),
 account_id uuid NOT NULL REFERENCES civilization_auth.account(account_id),
 verified_at timestamptz NOT NULL, approved_at timestamptz NOT NULL,
 CHECK(verified_at<=approved_at AND approved_at<verified_at+interval '120 seconds')
);
CREATE TABLE civilization_auth.recovery_consumption_v2(
 approval_hash text COLLATE "C" PRIMARY KEY REFERENCES civilization_auth.recovery_approval_v2(approval_hash),
 correlation_id uuid NOT NULL UNIQUE, recorded_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
DO $pol$
DECLARE t text;
BEGIN
 FOREACH t IN ARRAY ARRAY['recovery_approval_v2','recovery_consumption_v2'] LOOP
  EXECUTE format('ALTER TABLE civilization_auth.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE civilization_auth.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('CREATE POLICY owner_read ON civilization_auth.%I FOR SELECT TO civilization_auth_owner USING(true)',t);
  EXECUTE format('CREATE POLICY owner_insert ON civilization_auth.%I FOR INSERT TO civilization_auth_owner WITH CHECK(true)',t);
  EXECUTE format('CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON civilization_auth.%I FOR EACH ROW EXECUTE FUNCTION civilization_auth.reject_mutation()',t);
  EXECUTE format('CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON civilization_auth.%I FOR EACH STATEMENT EXECUTE FUNCTION civilization_auth.reject_mutation()',t);
  EXECUTE format('REVOKE ALL ON civilization_auth.%I FROM PUBLIC,civilization_auth_runtime,civilization_auth_recovery_approval_v2,civilization_auth_account_recovery_v1',t);
 END LOOP;
END $pol$;
-- Fresh account proof is a private input. Target chosen by the DB at proof approval, never supplied by browser.
CREATE FUNCTION civilization_auth.approve_account_recovery_v2(p_account uuid,p_evidence text,p_approval text,p_verified timestamptz) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE d civilization_auth.account_delivery_v1%ROWTYPE; n timestamptz; c integer;
BEGIN
 IF p_account IS NULL OR coalesce(p_evidence,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_approval,'') !~ '^[0-9a-f]{64}$' OR p_verified IS NULL OR NOT isfinite(p_verified) OR current_setting('transaction_isolation')<>'read committed' THEN RETURN false; END IF;
 PERFORM 1 FROM civilization_auth.account WHERE account_id=p_account AND account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 n:=clock_timestamp();
 IF p_verified>n OR n>=p_verified+interval '120 seconds' THEN RETURN false; END IF;
 SELECT x.* INTO d FROM civilization_auth.account_delivery_v1 x WHERE x.account_id=p_account AND NOT EXISTS(SELECT 1 FROM civilization_auth.account_delivery_resolution_v1 y WHERE y.attempt=x.attempt);
 IF NOT FOUND OR d.created_at>p_verified THEN RETURN false; END IF;
 INSERT INTO civilization_auth.recovery_approval_v2 VALUES(p_approval,p_evidence,d.attempt,p_account,p_verified,n) ON CONFLICT DO NOTHING;
 GET DIAGNOSTICS c=ROW_COUNT; RETURN c=1;
END $f$;
-- Exact target only. Approval lock -> epoch -> account -> session; never switch to a later attempt.
CREATE FUNCTION civilization_auth.consume_account_recovery_v2(p_approval text,p_corr uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE a civilization_auth.recovery_approval_v2%ROWTYPE; d civilization_auth.account_delivery_v1%ROWTYPE; r civilization_auth.atomic_receipt_v1%ROWTYPE; was_live boolean;
BEGIN
 IF coalesce(p_approval,'') !~ '^[0-9a-f]{64}$' OR p_corr IS NULL OR current_setting('transaction_isolation')<>'read committed' THEN RETURN false; END IF;
 -- Advisory lock is transaction-local; row cannot be updated due to append-only RLS.
 PERFORM pg_advisory_xact_lock(hashtextextended('civilization-recovery-v2:'||p_approval,0));
 SELECT * INTO a FROM civilization_auth.recovery_approval_v2 WHERE approval_hash=p_approval;
 IF NOT FOUND OR clock_timestamp()>=a.verified_at+interval '120 seconds' OR EXISTS(SELECT 1 FROM civilization_auth.recovery_consumption_v2 WHERE approval_hash=p_approval) THEN RETURN false; END IF;
 SELECT * INTO STRICT d FROM civilization_auth.account_delivery_v1 WHERE attempt=a.attempt AND account_id=a.account_id;
 IF EXISTS(SELECT 1 FROM civilization_auth.account_delivery_resolution_v1 WHERE attempt=d.attempt) THEN RETURN false; END IF;
 SELECT * INTO STRICT r FROM civilization_auth.atomic_receipt_v1 WHERE attempt=d.attempt AND session_id=d.session_id;
 SELECT (revoked_at IS NULL AND expires_at>clock_timestamp()) INTO STRICT was_live FROM civilization_auth.session WHERE session_id=d.session_id AND account_id=a.account_id AND token_hash=r.session_hash;
 IF was_live THEN PERFORM civilization_auth_coord.atomic_lock_v1(r.epoch,r.attempt,NULL,true); END IF;
 PERFORM 1 FROM civilization_auth.account WHERE account_id=a.account_id AND account_status='active' FOR NO KEY UPDATE;
 IF NOT FOUND OR clock_timestamp()>=a.verified_at+interval '120 seconds' OR EXISTS(SELECT 1 FROM civilization_auth.account_delivery_resolution_v1 WHERE attempt=d.attempt) THEN RETURN false; END IF;
 IF was_live THEN
  IF civilization_auth.atomic_recover_v1(r.epoch,r.attempt,p_corr) IS DISTINCT FROM 'session_inactive' THEN RAISE EXCEPTION 'RECOVERY_TARGET_EVIDENCE_DENIED'; END IF;
 END IF;
 IF NOT EXISTS(SELECT 1 FROM civilization_auth.session WHERE session_id=r.session_id AND account_id=a.account_id AND token_hash=r.session_hash AND (revoked_at IS NOT NULL OR expires_at<=clock_timestamp())) THEN RAISE EXCEPTION 'RECOVERY_TARGET_INACTIVE_NOT_PROVEN'; END IF;
 INSERT INTO civilization_auth.account_delivery_resolution_v1(attempt,disposition,correlation_id) VALUES(d.attempt,'recovered',p_corr);
 INSERT INTO civilization_auth.recovery_consumption_v2(approval_hash,correlation_id) VALUES(p_approval,p_corr);
 RETURN true;
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.approve_account_recovery_v2(uuid,text,text,timestamptz),civilization_auth.consume_account_recovery_v2(text,uuid) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth TO civilization_auth_recovery_approval_v2;
GRANT EXECUTE ON FUNCTION civilization_auth.approve_account_recovery_v2(uuid,text,text,timestamptz) TO civilization_auth_recovery_approval_v2;
REVOKE EXECUTE ON FUNCTION civilization_auth.recover_account_delivery_v1(uuid,uuid) FROM civilization_auth_account_recovery_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.consume_account_recovery_v2(text,uuid) TO civilization_auth_account_recovery_v1;
RESET ROLE;
COMMIT;
