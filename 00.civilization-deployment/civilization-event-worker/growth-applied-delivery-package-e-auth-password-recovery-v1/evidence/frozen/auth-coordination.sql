-- Owner-only installation. Fixed role contracts, no production execution implicit.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF current_user<>'civilization_auth_coord_owner' OR current_setting('civilization.auth_coord_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 THEN RAISE EXCEPTION 'AUTH_COORD_INSTALL_DENIED' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM pg_roles r WHERE r.rolname IN ('civilization_auth_coord_owner','civilization_auth_coord_admit_v1','civilization_auth_coord_lifecycle_v1','civilization_auth_coord_maintenance_v1') AND NOT r.rolcanlogin AND NOT r.rolinherit AND NOT r.rolsuper AND NOT r.rolbypassrls AND NOT r.rolcreaterole AND NOT r.rolcreatedb AND NOT r.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member=r.oid OR m.roleid=r.oid))<>4 THEN RAISE EXCEPTION 'AUTH_COORD_ROLE_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_namespace n WHERE n.nspname='civilization_auth_coord' AND n.nspowner=current_user::regrole AND NOT EXISTS(SELECT 1 FROM aclexplode(coalesce(n.nspacl,acldefault('n',n.nspowner))) a WHERE a.grantee<>n.nspowner)) OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='civilization_auth_coord'::regnamespace) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='civilization_auth_coord'::regnamespace) THEN RAISE EXCEPTION 'AUTH_COORD_SCHEMA_DENIED' USING ERRCODE='42501'; END IF;
END $gate$;
CREATE TABLE civilization_auth_coord.rate_v1 (
 minute bigint NOT NULL CHECK(minute>=0), route text COLLATE "C" NOT NULL,
 source text COLLATE "C" NOT NULL CHECK(source='' OR source ~ '^[0-9a-f]{64}$'),
 hits integer NOT NULL CHECK(hits BETWEEN 1 AND 60), PRIMARY KEY(minute,route,source)
);
CREATE TABLE civilization_auth_coord.proof_v1 (
 proof text COLLATE "C" PRIMARY KEY CHECK(proof ~ '^[0-9a-f]{64}$'), accepted bigint NOT NULL
);
CREATE INDEX proof_expiry_v1 ON civilization_auth_coord.proof_v1(accepted,proof);
CREATE TABLE civilization_auth_coord.browser_v1 (
 epoch text COLLATE "C" PRIMARY KEY CHECK(epoch ~ '^[0-9a-f]{64}$'),
 created bigint NOT NULL, expires bigint NOT NULL CHECK(expires=created+86400),
 phase text NOT NULL CHECK(phase IN ('ready','pending','running','active','uncertain','retired')),
 attempt text COLLATE "C" CHECK(attempt ~ '^[0-9a-f]{64}$'),
 pending_until bigint, session_hash text COLLATE "C" CHECK(session_hash ~ '^[0-9a-f]{64}$'),
 CHECK((phase='ready')=(attempt IS NULL)), CHECK((phase='pending')=(pending_until IS NOT NULL)),
 CHECK((phase='active')=(session_hash IS NOT NULL))
);
CREATE INDEX browser_expiry_v1 ON civilization_auth_coord.browser_v1(expires,epoch);
CREATE TABLE civilization_auth_coord.attempt_v1 (
 attempt text COLLATE "C" PRIMARY KEY CHECK(attempt ~ '^[0-9a-f]{64}$'),
 epoch text COLLATE "C" NOT NULL REFERENCES civilization_auth_coord.browser_v1(epoch) ON DELETE CASCADE,
 kind text NOT NULL CHECK(kind IN ('password','oauth','signup')), created bigint NOT NULL
);
CREATE INDEX attempt_epoch_v1 ON civilization_auth_coord.attempt_v1(epoch);
ALTER TABLE civilization_auth_coord.rate_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE civilization_auth_coord.rate_v1 FORCE ROW LEVEL SECURITY;
ALTER TABLE civilization_auth_coord.proof_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE civilization_auth_coord.proof_v1 FORCE ROW LEVEL SECURITY;
ALTER TABLE civilization_auth_coord.browser_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE civilization_auth_coord.browser_v1 FORCE ROW LEVEL SECURITY;
ALTER TABLE civilization_auth_coord.attempt_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE civilization_auth_coord.attempt_v1 FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON civilization_auth_coord.rate_v1 TO civilization_auth_coord_owner USING(true) WITH CHECK(true);
CREATE POLICY owner_only ON civilization_auth_coord.proof_v1 TO civilization_auth_coord_owner USING(true) WITH CHECK(true);
CREATE POLICY owner_only ON civilization_auth_coord.browser_v1 TO civilization_auth_coord_owner USING(true) WITH CHECK(true);
CREATE POLICY owner_only ON civilization_auth_coord.attempt_v1 TO civilization_auth_coord_owner USING(true) WITH CHECK(true);
-- One global fixed-minute ceiling + one route/source ceiling. Charge denied attempts to the global bucket.
-- Policy values are explicit review inputs before exposure, not a capacity measurement.
CREATE FUNCTION civilization_auth_coord.admit_v1(p_route text,p_source text,p_proof text,p_issued bigint) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE n bigint; b bigint; cap integer; c integer;
BEGIN
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint; b:=n/60;
 cap:=CASE p_route WHEN 'login' THEN 5 WHEN 'signup' THEN 3 WHEN 'oauth_start' THEN 6 WHEN 'oauth_callback' THEN 12 WHEN 'logout' THEN 6 WHEN 'continue' THEN 12 WHEN 'session' THEN 30 WHEN 'documents' THEN 12 ELSE 0 END;
 IF cap=0 OR coalesce(p_source,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_proof,'') !~ '^[0-9a-f]{64}$' OR p_issued IS NULL OR p_issued<n-30 OR p_issued>n+5 THEN RETURN false; END IF;
 INSERT INTO civilization_auth_coord.rate_v1 AS r VALUES(b,'global','',1) ON CONFLICT(minute,route,source) DO UPDATE SET hits=r.hits+1 WHERE r.hits<60;
 GET DIAGNOSTICS c=ROW_COUNT; IF c<>1 THEN RETURN false; END IF;
 INSERT INTO civilization_auth_coord.proof_v1 VALUES(p_proof,n) ON CONFLICT DO NOTHING;
 GET DIAGNOSTICS c=ROW_COUNT; IF c<>1 THEN RETURN false; END IF;
 INSERT INTO civilization_auth_coord.rate_v1 AS r VALUES(b,p_route,p_source,1) ON CONFLICT(minute,route,source) DO UPDATE SET hits=r.hits+1 WHERE r.hits<cap;
 GET DIAGNOSTICS c=ROW_COUNT; RETURN c=1;
END $f$;
-- Only the trusted identity owner may open an epoch. Never auto-create from a missing client cookie.
CREATE FUNCTION civilization_auth_coord.open_v1(p_epoch text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE n bigint; c integer;
BEGIN
 IF coalesce(p_epoch,'') !~ '^[0-9a-f]{64}$' THEN RETURN false; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 INSERT INTO civilization_auth_coord.browser_v1(epoch,created,expires,phase) VALUES(p_epoch,n,n+86400,'ready') ON CONFLICT DO NOTHING;
 GET DIAGNOSTICS c=ROW_COUNT; RETURN c=1;
END $f$;
CREATE FUNCTION civilization_auth_coord.begin_v1(p_epoch text,p_attempt text,p_kind text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r civilization_auth_coord.browser_v1%ROWTYPE; n bigint; c integer;
BEGIN
 IF coalesce(p_epoch,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_attempt,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_kind,'') NOT IN ('password','oauth','signup') THEN RETURN false; END IF;
 SELECT * INTO r FROM civilization_auth_coord.browser_v1 WHERE epoch=p_epoch FOR UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF n<r.created OR n>=r.expires OR NOT (r.phase='ready' OR (r.phase='pending' AND r.pending_until<=n)) THEN RETURN false; END IF;
 IF (SELECT count(*) FROM civilization_auth_coord.attempt_v1 WHERE epoch=p_epoch)>=32 THEN RETURN false; END IF;
 INSERT INTO civilization_auth_coord.attempt_v1 VALUES(p_attempt,p_epoch,p_kind,n) ON CONFLICT DO NOTHING;
 GET DIAGNOSTICS c=ROW_COUNT; IF c<>1 THEN RETURN false; END IF;
 UPDATE civilization_auth_coord.browser_v1 SET phase=CASE WHEN p_kind='oauth' THEN 'pending' ELSE 'running' END,attempt=p_attempt,pending_until=CASE WHEN p_kind='oauth' THEN least(n+300,r.expires) ELSE NULL END WHERE epoch=p_epoch;
 RETURN true;
END $f$;
CREATE FUNCTION civilization_auth_coord.dispatch_oauth_v1(p_epoch text,p_attempt text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r civilization_auth_coord.browser_v1%ROWTYPE; n bigint;
BEGIN
 SELECT * INTO r FROM civilization_auth_coord.browser_v1 WHERE epoch=p_epoch FOR UPDATE;
 IF NOT FOUND THEN RETURN false; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF r.phase<>'pending' OR r.attempt IS DISTINCT FROM p_attempt OR n<r.created OR n>=r.pending_until OR n>=r.expires THEN RETURN false; END IF;
 UPDATE civilization_auth_coord.browser_v1 SET phase='running',pending_until=NULL WHERE epoch=p_epoch; RETURN true;
END $f$;
CREATE FUNCTION civilization_auth_coord.cancel_pending_v1(p_epoch text,p_attempt text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE c integer;
BEGIN
 UPDATE civilization_auth_coord.browser_v1 SET phase='ready',attempt=NULL,pending_until=NULL WHERE epoch=p_epoch AND phase='pending' AND attempt=p_attempt;
 GET DIAGNOSTICS c=ROW_COUNT; RETURN c=1;
END $f$;
-- Trusted owner only. A generic HTTP failure is NOT evidence of no_effect.
-- No automatic recovery of running/uncertain/active epochs; external session reconciliation required.
CREATE FUNCTION civilization_auth_coord.settle_v1(p_epoch text,p_attempt text,p_outcome text,p_session text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE c integer;
BEGIN
 IF coalesce(p_outcome,'') NOT IN ('issued','no_effect','uncertain') OR (p_outcome='issued' AND coalesce(p_session,'') !~ '^[0-9a-f]{64}$') OR (p_outcome<>'issued' AND p_session IS NOT NULL) THEN RETURN false; END IF;
 UPDATE civilization_auth_coord.browser_v1 SET phase=CASE p_outcome WHEN 'issued' THEN 'active' WHEN 'no_effect' THEN 'ready' ELSE 'uncertain' END,attempt=CASE WHEN p_outcome='no_effect' THEN NULL ELSE attempt END,session_hash=p_session WHERE epoch=p_epoch AND phase='running' AND attempt=p_attempt;
 GET DIAGNOSTICS c=ROW_COUNT; RETURN c=1;
END $f$;
-- Called only after authoritative owner proves revocation of this exact session. Old epoch is never reopened.
CREATE FUNCTION civilization_auth_coord.retire_v1(p_epoch text,p_session text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE c integer;
BEGIN
 UPDATE civilization_auth_coord.browser_v1 SET phase='retired',session_hash=NULL WHERE epoch=p_epoch AND phase='active' AND session_hash=p_session;
 GET DIAGNOSTICS c=ROW_COUNT; RETURN c=1;
END $f$;
CREATE FUNCTION civilization_auth_coord.purge_v1(p_limit integer) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE n bigint; a integer; b integer; c integer;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 1000 THEN RAISE EXCEPTION 'AUTH_COORD_PURGE_DENIED' USING ERRCODE='42501'; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 WITH q AS (SELECT minute,route,source FROM civilization_auth_coord.rate_v1 WHERE minute<n/60-1440 ORDER BY minute,route,source LIMIT p_limit FOR UPDATE SKIP LOCKED) DELETE FROM civilization_auth_coord.rate_v1 r USING q WHERE (r.minute,r.route,r.source)=(q.minute,q.route,q.source);
 GET DIAGNOSTICS a=ROW_COUNT;
 WITH q AS (SELECT proof FROM civilization_auth_coord.proof_v1 WHERE accepted<n-86400 ORDER BY accepted,proof LIMIT p_limit FOR UPDATE SKIP LOCKED) DELETE FROM civilization_auth_coord.proof_v1 r USING q WHERE r.proof=q.proof;
 GET DIAGNOSTICS b=ROW_COUNT;
 -- Bound cascade work: at most one attempt per admitted request; preserve uncertain/running/active for reconciliation.
 WITH q AS (SELECT epoch FROM civilization_auth_coord.browser_v1 WHERE expires<n-86400 AND phase IN ('ready','pending','retired') ORDER BY expires,epoch LIMIT p_limit FOR UPDATE SKIP LOCKED) DELETE FROM civilization_auth_coord.browser_v1 r USING q WHERE r.epoch=q.epoch;
 GET DIAGNOSTICS c=ROW_COUNT; RETURN jsonb_build_object('rate',a,'proof',b,'browser',c);
END $f$;
REVOKE ALL ON ALL TABLES IN SCHEMA civilization_auth_coord FROM PUBLIC,civilization_auth_coord_admit_v1,civilization_auth_coord_lifecycle_v1,civilization_auth_coord_maintenance_v1;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA civilization_auth_coord FROM PUBLIC,civilization_auth_coord_admit_v1,civilization_auth_coord_lifecycle_v1,civilization_auth_coord_maintenance_v1;
GRANT USAGE ON SCHEMA civilization_auth_coord TO civilization_auth_coord_admit_v1,civilization_auth_coord_lifecycle_v1,civilization_auth_coord_maintenance_v1;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.admit_v1(text,text,text,bigint) TO civilization_auth_coord_admit_v1;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.open_v1(text),civilization_auth_coord.begin_v1(text,text,text),civilization_auth_coord.dispatch_oauth_v1(text,text),civilization_auth_coord.cancel_pending_v1(text,text),civilization_auth_coord.settle_v1(text,text,text,text),civilization_auth_coord.retire_v1(text,text) TO civilization_auth_coord_lifecycle_v1;
GRANT EXECUTE ON FUNCTION civilization_auth_coord.purge_v1(integer) TO civilization_auth_coord_maintenance_v1;
COMMIT;
