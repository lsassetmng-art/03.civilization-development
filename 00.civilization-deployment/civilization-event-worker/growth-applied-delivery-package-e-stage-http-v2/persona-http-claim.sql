-- Install only in a separately approved Persona database, as a superuser in one TX.
-- Roles are preprovisioned NOLOGIN, NOINHERIT; runtime login provisioned separately.
BEGIN;
SET LOCAL search_path=pg_catalog;
DO $gate$
BEGIN
 IF current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999
 OR current_setting('server_encoding') <> 'UTF8'
 OR current_setting('transaction_isolation') <> 'read committed'
 OR current_setting('r37e.http_claim_install_approved',true) IS DISTINCT FROM 'yes'
 OR current_user <> session_user
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper)
 OR to_regnamespace('persona_r37e_http') IS NOT NULL
 OR (SELECT count(*) FROM pg_roles WHERE rolname IN ('r37e_http_claim_owner_v1','r37e_http_claim_writer_v1') AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) <> 2
 OR EXISTS(SELECT 1 FROM pg_default_acl a JOIN pg_roles r ON r.oid=a.defaclrole WHERE r.rolname IN ('r37e_http_claim_owner_v1','r37e_http_claim_writer_v1'))
 OR EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles r ON r.oid IN (m.member,m.roleid) WHERE r.rolname IN ('r37e_http_claim_owner_v1','r37e_http_claim_writer_v1')) THEN
  RAISE EXCEPTION 'R37E_HTTP_CLAIM_INSTALL_DENIED' USING ERRCODE='42501';
 END IF;
END;
$gate$;
CREATE SCHEMA persona_r37e_http AUTHORIZATION r37e_http_claim_owner_v1;
REVOKE ALL ON SCHEMA persona_r37e_http FROM PUBLIC;
SET LOCAL ROLE r37e_http_claim_owner_v1;
CREATE TABLE persona_r37e_http.stage_claim_v1 (
 operation_id uuid PRIMARY KEY CHECK (operation_id <> '00000000-0000-0000-0000-000000000000'::uuid),
 deployment text NOT NULL CHECK (deployment ~ '^[A-Za-z0-9._:-]{1,128}$'),
 preview_sha256 text NOT NULL CHECK (preview_sha256 ~ '^[0-9a-f]{64}$'),
 actor_sha256 text NOT NULL CHECK (actor_sha256 ~ '^[0-9a-f]{64}$'),
 expires_at bigint NOT NULL CHECK (expires_at > 0),
 claimed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 claim_xid xid8 NOT NULL DEFAULT pg_current_xact_id()
);
ALTER TABLE persona_r37e_http.stage_claim_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37e_http.stage_claim_v1 FORCE ROW LEVEL SECURITY;
CREATE POLICY claim_owner_insert ON persona_r37e_http.stage_claim_v1 FOR INSERT TO r37e_http_claim_owner_v1 WITH CHECK (true);
-- Read only for owner-side evidence audits; never granted to HTTP caller.
CREATE POLICY claim_owner_select ON persona_r37e_http.stage_claim_v1 FOR SELECT TO r37e_http_claim_owner_v1 USING (true);
REVOKE ALL ON persona_r37e_http.stage_claim_v1 FROM PUBLIC,r37e_http_claim_writer_v1;
CREATE FUNCTION persona_r37e_http.immutable_v1() RETURNS trigger
 LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN RAISE EXCEPTION 'R37E_HTTP_CLAIM_IMMUTABLE' USING ERRCODE='42501'; END;
$$;
REVOKE ALL ON FUNCTION persona_r37e_http.immutable_v1() FROM PUBLIC;
CREATE TRIGGER claim_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON persona_r37e_http.stage_claim_v1 FOR EACH STATEMENT EXECUTE FUNCTION persona_r37e_http.immutable_v1();
CREATE FUNCTION persona_r37e_http.claim_stage_v1(p_operation uuid,p_deployment text,p_preview text,p_actor text,p_expiry bigint)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE t bigint; n bigint;
BEGIN
 t:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF p_operation IS NULL OR p_operation='00000000-0000-0000-0000-000000000000'::uuid
 OR p_deployment IS NULL OR p_deployment !~ '^[A-Za-z0-9._:-]{1,128}$'
 OR p_preview IS NULL OR p_preview !~ '^[0-9a-f]{64}$'
 OR p_actor IS NULL OR p_actor !~ '^[0-9a-f]{64}$'
 OR p_expiry IS NULL OR p_expiry<=t OR p_expiry>t+120 THEN
  RAISE EXCEPTION 'R37E_HTTP_CLAIM_DENIED' USING ERRCODE='42501';
 END IF;
 INSERT INTO persona_r37e_http.stage_claim_v1(operation_id,deployment,preview_sha256,actor_sha256,expires_at)
 VALUES(p_operation,p_deployment,p_preview,p_actor,p_expiry) ON CONFLICT(operation_id) DO NOTHING;
 GET DIAGNOSTICS n=ROW_COUNT;
 -- Conflict waits must not return a stale claim. An exception rolls back the insert.
 IF p_expiry<=floor(extract(epoch FROM clock_timestamp()))::bigint THEN
  RAISE EXCEPTION 'R37E_HTTP_CLAIM_EXPIRED' USING ERRCODE='42501';
 END IF;
 RETURN n=1;
END;
$$;
REVOKE ALL ON FUNCTION persona_r37e_http.claim_stage_v1(uuid,text,text,text,bigint) FROM PUBLIC;
GRANT USAGE ON SCHEMA persona_r37e_http TO r37e_http_claim_writer_v1;
GRANT EXECUTE ON FUNCTION persona_r37e_http.claim_stage_v1(uuid,text,text,text,bigint) TO r37e_http_claim_writer_v1;
RESET ROLE;
COMMIT;
