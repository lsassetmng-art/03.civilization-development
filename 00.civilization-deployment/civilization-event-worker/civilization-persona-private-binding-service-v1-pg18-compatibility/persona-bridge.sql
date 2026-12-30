-- Trusted server verifies exact token with Auth before calling this boundary.
-- No grant on 205 itself, no application data writes, no public route.
BEGIN;
SET LOCAL search_path=pg_catalog;
DO $gate$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) OR current_setting('integration.d1_bridge_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='integration.require_actor_session_v1(uuid)'::regprocedure AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='b176d54363eaff75b056a185ad268f5c') THEN RAISE EXCEPTION 'D1_PERSONA_BRIDGE_INSTALL_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='d1_persona_bridge_executor_v1' AND NOT rolcanlogin AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication AND NOT rolsuper AND NOT rolbypassrls AND NOT rolinherit) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('d1_persona_bridge_executor_v1')) OR has_function_privilege('d1_persona_bridge_executor_v1','integration.require_actor_session_v1(uuid)','EXECUTE') THEN RAISE EXCEPTION 'D1_PERSONA_BRIDGE_ROLE_DENIED'; END IF;
END $gate$;
CREATE FUNCTION integration.private_verify_persona_session_v1(p_claims jsonb)
RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp SET row_security=off AS $body$
DECLARE result uuid;
BEGIN
 IF jsonb_typeof(p_claims) IS DISTINCT FROM 'object' OR octet_length(p_claims::text)>4096 OR (SELECT count(*) FROM jsonb_object_keys(p_claims))<>9 OR NOT (p_claims ?& ARRAY['iss','aud','sub','session_id','role','aal','is_anonymous','iat','exp']) OR p_claims->>'aud' IS DISTINCT FROM 'authenticated' THEN RAISE EXCEPTION 'D1_PERSONA_CLAIMS_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='integration.require_actor_session_v1(uuid)'::regprocedure AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='b176d54363eaff75b056a185ad268f5c') THEN RAISE EXCEPTION 'D1_PERSONA_GUARD_CHANGED' USING ERRCODE='42501'; END IF;
 -- Verified claims are supplied only by the private server. Clear legacy GUCs.
 PERFORM set_config('request.jwt.claim','',true);
 PERFORM set_config('request.jwt.claim.sub','',true);
 PERFORM set_config('request.jwt.claims',p_claims::text,true);
 result:=integration.require_actor_session_v1((p_claims->>'sub')::uuid);
 -- Keep row locks until transaction end, not the claim context.
 PERFORM set_config('request.jwt.claims','',true);
 RETURN result;
END $body$;
REVOKE ALL ON FUNCTION integration.private_verify_persona_session_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA integration TO d1_persona_bridge_executor_v1;
GRANT EXECUTE ON FUNCTION integration.private_verify_persona_session_v1(jsonb) TO d1_persona_bridge_executor_v1;
DO $acl$
DECLARE r text;
BEGIN
 FOREACH r IN ARRAY ARRAY['anon','authenticated','service_role'] LOOP
  IF has_function_privilege(r,'integration.private_verify_persona_session_v1(jsonb)','EXECUTE') THEN RAISE EXCEPTION 'D1_PERSONA_BRIDGE_ACL_DENIED'; END IF;
 END LOOP;
 IF has_table_privilege('d1_persona_bridge_executor_v1','auth.users','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') OR has_table_privilege('d1_persona_bridge_executor_v1','auth.sessions','SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER') OR has_function_privilege('d1_persona_bridge_executor_v1','integration.require_actor_session_v1(uuid)','EXECUTE') THEN RAISE EXCEPTION 'D1_PERSONA_BRIDGE_DIRECT_ACCESS_DENIED'; END IF;
END $acl$;
COMMIT;
