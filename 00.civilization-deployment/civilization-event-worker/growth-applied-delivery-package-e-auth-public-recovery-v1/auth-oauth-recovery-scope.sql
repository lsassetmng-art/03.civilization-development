-- Additive durable OAuth recovery target store. No login/session/account authority.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF current_user<>'civilization_oauth_recovery_scope_owner' OR current_setting('civilization.oauth_recovery_scope_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'OAUTH_RECOVERY_SCOPE_INSTALL_DENIED' USING ERRCODE='42501'; END IF;
 IF (SELECT count(*) FROM pg_roles r WHERE r.rolname IN ('civilization_oauth_recovery_scope_owner','civilization_oauth_recovery_scope_runtime_v1','civilization_oauth_recovery_scope_maintenance_v1') AND NOT r.rolcanlogin AND NOT r.rolinherit AND NOT r.rolsuper AND NOT r.rolbypassrls AND NOT r.rolcreaterole AND NOT r.rolcreatedb AND NOT r.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members m WHERE m.member=r.oid OR m.roleid=r.oid))<>3 THEN RAISE EXCEPTION 'OAUTH_RECOVERY_SCOPE_ROLE_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_namespace n WHERE n.nspname='civilization_oauth_recovery_scope' AND n.nspowner=current_user::regrole AND NOT EXISTS(SELECT 1 FROM aclexplode(coalesce(n.nspacl,acldefault('n',n.nspowner))) a WHERE a.grantee<>n.nspowner)) OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='civilization_oauth_recovery_scope'::regnamespace) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='civilization_oauth_recovery_scope'::regnamespace) THEN RAISE EXCEPTION 'OAUTH_RECOVERY_SCOPE_SCHEMA_DENIED' USING ERRCODE='42501'; END IF;
END $gate$;
CREATE TABLE civilization_oauth_recovery_scope.request_v1 (
 state_sha256 text COLLATE "C" PRIMARY KEY CHECK(state_sha256 ~ '^[0-9a-f]{64}$'),
 provider text NOT NULL CHECK(provider IN ('google','yahoo')),
 browser_binding text COLLATE "C" NOT NULL CHECK(browser_binding ~ '^[0-9a-f]{64}$'),
 purpose text NOT NULL CHECK(purpose IN ('account','signup')),
 epoch text COLLATE "C" CHECK(epoch ~ '^[0-9a-f]{64}$'),
 attempt text COLLATE "C" CHECK(attempt ~ '^[0-9a-f]{64}$'),
 operation_hash text COLLATE "C" CHECK(operation_hash ~ '^[0-9a-f]{64}$'),
 created bigint NOT NULL CHECK(created BETWEEN 1 AND 253402300499),
 expires bigint NOT NULL CHECK(expires=created+300),
 consumed_at bigint CHECK(consumed_at>=created AND consumed_at<expires),
 CHECK((purpose='account' AND epoch IS NULL AND attempt IS NULL AND operation_hash IS NULL) OR (epoch IS NOT NULL AND attempt IS NOT NULL AND operation_hash IS NOT NULL))
);
CREATE INDEX scope_expiry_v1 ON civilization_oauth_recovery_scope.request_v1(expires,state_sha256);
ALTER TABLE civilization_oauth_recovery_scope.request_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE civilization_oauth_recovery_scope.request_v1 FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON civilization_oauth_recovery_scope.request_v1 TO civilization_oauth_recovery_scope_owner USING(true) WITH CHECK(true);
CREATE FUNCTION civilization_oauth_recovery_scope.put_v1(p_state text,p_provider text,p_browser text,p_purpose text,p_epoch text,p_attempt text,p_operation text,p_created bigint,p_expires bigint) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE n bigint; c integer;
BEGIN
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF p_created IS NULL OR p_expires IS NULL OR p_created>n OR p_created<n-30 OR p_expires<>p_created+300 THEN RETURN false; END IF;
 INSERT INTO civilization_oauth_recovery_scope.request_v1(state_sha256,provider,browser_binding,purpose,epoch,attempt,operation_hash,created,expires) VALUES(p_state,p_provider,p_browser,p_purpose,p_epoch,p_attempt,p_operation,p_created,p_expires) ON CONFLICT DO NOTHING;
 GET DIAGNOSTICS c=ROW_COUNT; RETURN c=1;
END $f$;
CREATE FUNCTION civilization_oauth_recovery_scope.take_v1(p_state text,p_provider text,p_browser text,p_epoch text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r civilization_oauth_recovery_scope.request_v1%ROWTYPE; n bigint;
BEGIN
 IF coalesce(p_state,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_browser,'') !~ '^[0-9a-f]{64}$' OR coalesce(p_provider,'') NOT IN ('google','yahoo') OR (p_epoch IS NOT NULL AND p_epoch !~ '^[0-9a-f]{64}$') THEN RETURN NULL; END IF;
 SELECT * INTO r FROM civilization_oauth_recovery_scope.request_v1 WHERE state_sha256=p_state AND provider=p_provider AND browser_binding=p_browser AND epoch IS NOT DISTINCT FROM p_epoch FOR UPDATE;
 IF NOT FOUND THEN RETURN NULL; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF r.consumed_at IS NOT NULL OR n<r.created OR n>=r.expires THEN RETURN NULL; END IF;
 UPDATE civilization_oauth_recovery_scope.request_v1 SET consumed_at=n WHERE state_sha256=p_state;
 RETURN jsonb_build_object('stateHash',r.state_sha256,'provider',r.provider,'browserBinding',r.browser_binding,'purpose',r.purpose,'epoch',r.epoch,'attempt',r.attempt,'operationHash',r.operation_hash,'created',r.created,'expires',r.expires);
END $f$;
CREATE FUNCTION civilization_oauth_recovery_scope.purge_v1(p_limit integer) RETURNS integer LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE n bigint; affected integer;
BEGIN
 IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 1000 THEN RAISE EXCEPTION 'OAUTH_RECOVERY_SCOPE_PURGE_DENIED' USING ERRCODE='42501'; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 WITH batch AS (SELECT state_sha256 FROM civilization_oauth_recovery_scope.request_v1 WHERE expires<=n-86400 ORDER BY expires,state_sha256 LIMIT p_limit FOR UPDATE SKIP LOCKED)
 DELETE FROM civilization_oauth_recovery_scope.request_v1 r USING batch b WHERE r.state_sha256=b.state_sha256;
 GET DIAGNOSTICS affected=ROW_COUNT; RETURN affected;
END $f$;
REVOKE ALL ON ALL TABLES IN SCHEMA civilization_oauth_recovery_scope FROM PUBLIC,civilization_oauth_recovery_scope_runtime_v1,civilization_oauth_recovery_scope_maintenance_v1;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA civilization_oauth_recovery_scope FROM PUBLIC,civilization_oauth_recovery_scope_runtime_v1,civilization_oauth_recovery_scope_maintenance_v1;
GRANT USAGE ON SCHEMA civilization_oauth_recovery_scope TO civilization_oauth_recovery_scope_runtime_v1,civilization_oauth_recovery_scope_maintenance_v1;
GRANT EXECUTE ON FUNCTION civilization_oauth_recovery_scope.put_v1(text,text,text,text,text,text,text,bigint,bigint),civilization_oauth_recovery_scope.take_v1(text,text,text,text) TO civilization_oauth_recovery_scope_runtime_v1;
GRANT EXECUTE ON FUNCTION civilization_oauth_recovery_scope.purge_v1(integer) TO civilization_oauth_recovery_scope_maintenance_v1;
COMMIT;
