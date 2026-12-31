-- Coordinated cutover. Independent approval registry; no raw browser or session secret.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF current_user<>'civilization_auth_coord_owner' OR current_setting('civilization.auth_epoch_authority_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'AUTH_EPOCH_INSTALL_DENIED' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM pg_roles r WHERE r.rolname IN ('civilization_auth_epoch_approver_v1','civilization_auth_epoch_consumer_v1') AND NOT r.rolcanlogin AND NOT r.rolinherit AND NOT r.rolsuper AND NOT r.rolbypassrls AND NOT r.rolcreaterole AND NOT r.rolcreatedb AND NOT r.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member=r.oid OR m.roleid=r.oid))<>2 THEN RAISE EXCEPTION 'AUTH_EPOCH_ROLE_DENIED' USING ERRCODE='42501'; END IF;
 IF to_regclass('civilization_auth_coord.epoch_approval_v1') IS NOT NULL THEN RAISE EXCEPTION 'AUTH_EPOCH_ALREADY_INSTALLED' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM pg_proc p WHERE (p.oid,md5(p.prosrc)) IN ((to_regprocedure('civilization_auth_coord.open_v1(text)'),'7bb3cffd4ca6fb333057de70eb5ff3b6'),(to_regprocedure('civilization_auth_coord.begin_v1(text,text,text)'),'128fae888f6e56c05b673e473d0de3fb'),(to_regprocedure('civilization_auth_coord.atomic_finish_v1(text,text,text,text)'),'8b8a54d7681d2b2cca8dd5535118e543')) AND p.proowner=current_user::regrole AND p.prosecdef AND p.proconfig=ARRAY['search_path=pg_catalog, pg_temp'])<>3 THEN RAISE EXCEPTION 'AUTH_EPOCH_BASELINE_DENIED' USING ERRCODE='42501'; END IF;
 LOCK TABLE civilization_auth_coord.browser_v1 IN ACCESS EXCLUSIVE MODE;
 IF EXISTS(SELECT 1 FROM civilization_auth_coord.browser_v1) THEN RAISE EXCEPTION 'AUTH_EPOCH_LEGACY_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT has_function_privilege('civilization_auth_coord_lifecycle_v1','civilization_auth_coord.open_v1(text)','EXECUTE') OR has_function_privilege('civilization_auth_coord_lifecycle_v1','civilization_auth_coord.settle_v1(text,text,text,text)','EXECUTE') THEN RAISE EXCEPTION 'AUTH_EPOCH_CUTOVER_DENIED' USING ERRCODE='42501'; END IF;
END $gate$;
CREATE TABLE civilization_auth_coord.epoch_approval_v1(
 approval_hash text COLLATE "C" PRIMARY KEY CHECK(approval_hash ~ '^[0-9a-f]{64}$'),
 evidence_hash text COLLATE "C" UNIQUE NOT NULL CHECK(evidence_hash ~ '^[0-9a-f]{64}$'),
 mode text NOT NULL CHECK(mode IN ('first','rotate','replace_ready')),
 predecessor text COLLATE "C" CHECK(predecessor ~ '^[0-9a-f]{64}$'),
 approved bigint NOT NULL, expires bigint NOT NULL CHECK(expires=approved+300),
 consumed bigint, successor text COLLATE "C" UNIQUE CHECK(successor ~ '^[0-9a-f]{64}$'),
 CHECK((mode='first')=(predecessor IS NULL)), CHECK((consumed IS NULL)=(successor IS NULL)),
 CHECK(consumed IS NULL OR (consumed>=approved AND consumed<expires)), CHECK(successor IS NULL OR successor IS DISTINCT FROM predecessor)
);
-- A predecessor may have at most one successfully committed successor, even after browser-row purge.
CREATE UNIQUE INDEX epoch_one_successor_v1 ON civilization_auth_coord.epoch_approval_v1(predecessor) WHERE consumed IS NOT NULL AND predecessor IS NOT NULL;
ALTER TABLE civilization_auth_coord.epoch_approval_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE civilization_auth_coord.epoch_approval_v1 FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON civilization_auth_coord.epoch_approval_v1 TO civilization_auth_coord_owner USING(true) WITH CHECK(true);
CREATE FUNCTION civilization_auth_coord.approve_epoch_v1(p_approval text,p_evidence text,p_mode text,p_previous text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE n bigint; c integer;
BEGIN
 IF coalesce(p_approval,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_evidence,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_mode,'') NOT IN ('first','rotate','replace_ready') OR (p_mode='first' AND p_previous IS NOT NULL) OR (p_mode<>'first' AND coalesce(p_previous,'') !~ '^[0-9a-f]{64}$') THEN RETURN false; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 INSERT INTO civilization_auth_coord.epoch_approval_v1(approval_hash,evidence_hash,mode,predecessor,approved,expires) VALUES(p_approval,p_evidence,p_mode,p_previous,n,n+300) ON CONFLICT DO NOTHING;
 GET DIAGNOSTICS c=ROW_COUNT; RETURN c=1;
END $f$;
-- Trusted independent approval authority can inspect only an exact evidence record.
CREATE FUNCTION civilization_auth_coord.inspect_epoch_v1(p_evidence text) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE a civilization_auth_coord.epoch_approval_v1%ROWTYPE; n bigint;
BEGIN
 IF coalesce(p_evidence,'') !~ '^[0-9a-f]{64}(p_approval text,p_mode text,p_previous text,p_successor text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE a civilization_auth_coord.epoch_approval_v1%ROWTYPE; b civilization_auth_coord.browser_v1%ROWTYPE; n bigint;
BEGIN
 IF current_setting('transaction_isolation')<>'read committed' OR coalesce(p_approval,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_successor,'') !~ '^[0-9a-f]{64}$' OR p_successor IS NOT DISTINCT FROM p_previous THEN RETURN false; END IF;
 SELECT * INTO a FROM civilization_auth_coord.epoch_approval_v1 WHERE approval_hash=p_approval FOR UPDATE;
 IF NOT FOUND OR a.consumed IS NOT NULL OR a.mode IS DISTINCT FROM p_mode OR a.predecessor IS DISTINCT FROM p_previous THEN RETURN false; END IF;
 IF p_previous IS NOT NULL THEN
  SELECT * INTO b FROM civilization_auth_coord.browser_v1 WHERE epoch=p_previous FOR UPDATE;
  IF NOT FOUND OR b.session_hash IS NOT NULL OR EXISTS(SELECT 1 FROM civilization_auth_coord.epoch_approval_v1 WHERE predecessor=p_previous AND consumed IS NOT NULL) THEN RETURN false; END IF;
  IF p_mode='rotate' THEN IF b.phase<>'retired' THEN RETURN false; END IF;
  ELSIF p_mode='replace_ready' THEN
   IF b.phase<>'ready' OR EXISTS(SELECT 1 FROM civilization_auth_coord.attempt_v1 WHERE epoch=p_previous) OR NOT EXISTS(SELECT 1 FROM civilization_auth_coord.epoch_approval_v1 WHERE successor=p_previous AND consumed IS NOT NULL) THEN RETURN false; END IF;
  ELSE RETURN false; END IF;
 END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF n<a.approved OR n>=a.expires THEN RETURN false; END IF;
 -- The owner-only function is reused, but direct lifecycle execution is revoked at cutover.
 IF NOT civilization_auth_coord.open_v1(p_successor) THEN RETURN false; END IF;
 IF p_mode='replace_ready' THEN DELETE FROM civilization_auth_coord.browser_v1 WHERE epoch=p_previous; END IF;
 -- Any conflict or crash rolls back both new browser and consumption, never just one.
 UPDATE civilization_auth_coord.epoch_approval_v1 SET consumed=n,successor=p_successor WHERE approval_hash=p_approval;
 RETURN true;
END $f$;
REVOKE ALL ON civilization_auth_coord.epoch_approval_v1 FROM PUBLIC,civilization_auth_epoch_approver_v1,civilization_auth_epoch_consumer_v1;
REVOKE ALL ON FUNCTION civilization_auth_coord.approve_epoch_v1(text,text,text,text),civilization_auth_coord.inspect_epoch_v1(text),civilization_auth_coord.consume_epoch_v1(text,text,text,text) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth_coord TO civilization_auth_epoch_approver_v1,civilization_auth_epoch_consumer_v1;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.approve_epoch_v1(text,text,text,text),civilization_auth_coord.inspect_epoch_v1(text) TO civilization_auth_epoch_approver_v1;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.consume_epoch_v1(text,text,text,text) TO civilization_auth_epoch_consumer_v1;
REVOKE EXECUTE ON FUNCTION civilization_auth_coord.open_v1(text) FROM PUBLIC,civilization_auth_coord_lifecycle_v1;
COMMIT;
 THEN RETURN NULL; END IF;
 SELECT * INTO a FROM civilization_auth_coord.epoch_approval_v1 WHERE evidence_hash=p_evidence;
 IF NOT FOUND THEN RETURN NULL; END IF;
 n:=floor(extract(epoch FROM statement_timestamp()))::bigint;
 RETURN jsonb_build_object('status',CASE WHEN a.consumed IS NOT NULL THEN 'consumed' WHEN n>=a.expires THEN 'expired' ELSE 'pending' END,'mode',a.mode,'previous',a.predecessor,'successor',a.successor);
END $f$;
CREATE FUNCTION civilization_auth_coord.consume_epoch_v1(p_approval text,p_mode text,p_previous text,p_successor text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE a civilization_auth_coord.epoch_approval_v1%ROWTYPE; b civilization_auth_coord.browser_v1%ROWTYPE; n bigint;
BEGIN
 IF current_setting('transaction_isolation')<>'read committed' OR coalesce(p_approval,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_successor,'') !~ '^[0-9a-f]{64}$' OR p_successor IS NOT DISTINCT FROM p_previous THEN RETURN false; END IF;
 SELECT * INTO a FROM civilization_auth_coord.epoch_approval_v1 WHERE approval_hash=p_approval FOR UPDATE;
 IF NOT FOUND OR a.consumed IS NOT NULL OR a.mode IS DISTINCT FROM p_mode OR a.predecessor IS DISTINCT FROM p_previous THEN RETURN false; END IF;
 IF p_previous IS NOT NULL THEN
  SELECT * INTO b FROM civilization_auth_coord.browser_v1 WHERE epoch=p_previous FOR UPDATE;
  IF NOT FOUND OR b.session_hash IS NOT NULL OR EXISTS(SELECT 1 FROM civilization_auth_coord.epoch_approval_v1 WHERE predecessor=p_previous AND consumed IS NOT NULL) THEN RETURN false; END IF;
  IF p_mode='rotate' THEN IF b.phase<>'retired' THEN RETURN false; END IF;
  ELSIF p_mode='replace_ready' THEN
   IF b.phase<>'ready' OR EXISTS(SELECT 1 FROM civilization_auth_coord.attempt_v1 WHERE epoch=p_previous) OR NOT EXISTS(SELECT 1 FROM civilization_auth_coord.epoch_approval_v1 WHERE successor=p_previous AND consumed IS NOT NULL) THEN RETURN false; END IF;
  ELSE RETURN false; END IF;
 END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF n<a.approved OR n>=a.expires THEN RETURN false; END IF;
 -- The owner-only function is reused, but direct lifecycle execution is revoked at cutover.
 IF NOT civilization_auth_coord.open_v1(p_successor) THEN RETURN false; END IF;
 IF p_mode='replace_ready' THEN DELETE FROM civilization_auth_coord.browser_v1 WHERE epoch=p_previous; END IF;
 -- Any conflict or crash rolls back both new browser and consumption, never just one.
 UPDATE civilization_auth_coord.epoch_approval_v1 SET consumed=n,successor=p_successor WHERE approval_hash=p_approval;
 RETURN true;
END $f$;
REVOKE ALL ON civilization_auth_coord.epoch_approval_v1 FROM PUBLIC,civilization_auth_epoch_approver_v1,civilization_auth_epoch_consumer_v1;
REVOKE ALL ON FUNCTION civilization_auth_coord.approve_epoch_v1(text,text,text,text),civilization_auth_coord.consume_epoch_v1(text,text,text,text) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth_coord TO civilization_auth_epoch_approver_v1,civilization_auth_epoch_consumer_v1;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.approve_epoch_v1(text,text,text,text) TO civilization_auth_epoch_approver_v1;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.consume_epoch_v1(text,text,text,text) TO civilization_auth_epoch_consumer_v1;
REVOKE EXECUTE ON FUNCTION civilization_auth_coord.open_v1(text) FROM PUBLIC,civilization_auth_coord_lifecycle_v1;
COMMIT;
