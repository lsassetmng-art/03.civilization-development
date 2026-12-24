-- Same-transaction verified Persona session, before writing any reserved key.
-- Reuses exact D1 bridge and R3 capability; no new identity or session table.
BEGIN;
SET LOCAL search_path=pg_catalog; SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='25s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('personaos.r37c_a_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_A_AUTH_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('integration.private_verify_persona_session_v1(jsonb)') AND prosecdef AND md5(prosrc)='375ba4ac3b8b9a4c316602b538b81972') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('integration.require_actor_session_v1(uuid)') AND NOT prosecdef AND md5(prosrc)='b176d54363eaff75b056a185ad268f5c') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.cap_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text)') AND proowner=to_regrole('persona_r37c_key_storage_owner_v1') AND prosecdef AND md5(prosrc)='163d42f91421914e7cc4ca9390da1413') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.cap_revoke_v1(uuid,text,text,bytea,bytea)') AND proowner=to_regrole('persona_r37c_key_storage_owner_v1') AND prosecdef AND md5(prosrc)='5b37bff7edfbfcdd57568e578d940c53') OR to_regprocedure('persona_r37c_control.require_pin_v1(text,text)') IS NULL THEN RAISE EXCEPTION 'R37C_A_AUTH_BASELINE_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid IN(to_regrole('persona_r37c_key_storage_owner_v1'),to_regrole('r37c_enroll_cap_v1'),to_regrole('r37c_revoke_cap_v1')) OR member IN(to_regrole('persona_r37c_key_storage_owner_v1'),to_regrole('r37c_enroll_cap_v1'),to_regrole('r37c_revoke_cap_v1'))) THEN RAISE EXCEPTION 'R37C_A_AUTH_MEMBERSHIP_DENIED'; END IF;
END $gate$;
GRANT USAGE ON SCHEMA integration TO persona_r37c_key_storage_owner_v1;
GRANT EXECUTE ON FUNCTION integration.private_verify_persona_session_v1(jsonb) TO persona_r37c_key_storage_owner_v1;
SET LOCAL ROLE persona_r37c_key_storage_owner_v1;
CREATE FUNCTION persona_r37c_keys.a_verify_session_v1(k text,c jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE u uuid; BEGIN
 PERFORM persona_r37c_management.cap_assert_v1(k);
 IF jsonb_typeof(c) IS DISTINCT FROM 'object' OR c->>'aal' IS DISTINCT FROM 'aal2' OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('integration.private_verify_persona_session_v1(jsonb)') AND prosecdef AND md5(prosrc)='375ba4ac3b8b9a4c316602b538b81972') THEN RAISE EXCEPTION 'R37C_A_MFA_DENIED' USING ERRCODE='42501'; END IF;
 u:=integration.private_verify_persona_session_v1(c); IF u IS NULL OR u IS DISTINCT FROM (c->>'sub')::uuid THEN RAISE EXCEPTION 'R37C_A_SESSION_DENIED' USING ERRCODE='42501'; END IF; RETURN u;
END $f$;
CREATE FUNCTION persona_r37c_keys.a_require_manager_v1(k text,ref uuid,dep text,manifest text,c jsonb) RETURNS void LANGUAGE plpgsql VOLATILE SET search_path=pg_catalog AS $f$
DECLARE o jsonb; u uuid; BEGIN
 PERFORM persona_r37c_management.cap_assert_v1(k);
 PERFORM persona_r37c_control.require_pin_v1(dep,manifest);
 o:=persona_r37c_management.cap_pending_v1(k,ref,dep,manifest);
 u:=persona_r37c_keys.a_verify_session_v1(k,c);
 IF o->'manager'->>'persona_user_id' IS DISTINCT FROM u::text OR o->'manager'->>'persona_session_id' IS DISTINCT FROM c->>'session_id' THEN RAISE EXCEPTION 'R37C_A_MANAGER_SESSION_DENIED' USING ERRCODE='42501'; END IF;
END $f$;
CREATE FUNCTION persona_r37c_keys.a_enroll_v1(ref uuid,dep text,manifest text,raw bytea,sig bytea,proof bytea,proof_sig bytea,pub text,c jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 PERFORM persona_r37c_keys.a_require_manager_v1('enroll',ref,dep,manifest,c);
 RETURN persona_r37c_keys.cap_enroll_v1(ref,dep,manifest,raw,sig,proof,proof_sig,pub);
END $f$;
CREATE FUNCTION persona_r37c_keys.a_revoke_v1(ref uuid,dep text,manifest text,raw bytea,sig bytea,c jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 PERFORM persona_r37c_keys.a_require_manager_v1('revoke',ref,dep,manifest,c);
 RETURN persona_r37c_keys.cap_revoke_v1(ref,dep,manifest,raw,sig);
END $f$;
REVOKE ALL ON FUNCTION persona_r37c_keys.a_verify_session_v1(text,jsonb),persona_r37c_keys.a_require_manager_v1(text,uuid,text,text,jsonb),persona_r37c_keys.a_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text,jsonb),persona_r37c_keys.a_revoke_v1(uuid,text,text,bytea,bytea,jsonb) FROM PUBLIC,anon,authenticated,service_role;
-- Former raw capabilities are no longer granted to runtime roles; the owner calls them internally.
REVOKE EXECUTE ON FUNCTION persona_r37c_keys.cap_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text) FROM r37c_enroll_cap_v1;
REVOKE EXECUTE ON FUNCTION persona_r37c_keys.cap_revoke_v1(uuid,text,text,bytea,bytea) FROM r37c_revoke_cap_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_keys.a_verify_session_v1(text,jsonb) TO r37c_enroll_cap_v1,r37c_revoke_cap_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_keys.a_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text,jsonb) TO r37c_enroll_cap_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_keys.a_revoke_v1(uuid,text,text,bytea,bytea,jsonb) TO r37c_revoke_cap_v1;
RESET ROLE;
DO $acl$ DECLARE r text; BEGIN
 FOREACH r IN ARRAY ARRAY['r37c_enroll_cap_v1','r37c_revoke_cap_v1','r37c_a_management_issuer_v1','r37c_a_control_writer_v1'] LOOP
  IF has_function_privilege(r,'integration.private_verify_persona_session_v1(jsonb)','EXECUTE') OR has_function_privilege(r,'persona_r37c_keys.cap_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text)','EXECUTE') OR has_function_privilege(r,'persona_r37c_keys.cap_revoke_v1(uuid,text,text,bytea,bytea)','EXECUTE') OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='auth'::regnamespace AND c.relkind IN ('r','p') AND (has_table_privilege(r,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege(r,c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) THEN RAISE EXCEPTION 'R37C_A_AUTH_ACL_DENIED'; END IF;
 END LOOP;
 IF has_function_privilege('r37c_revoke_cap_v1','persona_r37c_keys.a_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text,jsonb)','EXECUTE') OR has_function_privilege('r37c_enroll_cap_v1','persona_r37c_keys.a_revoke_v1(uuid,text,text,bytea,bytea,jsonb)','EXECUTE') THEN RAISE EXCEPTION 'R37C_A_AUTH_CROSS_DENIED'; END IF;
END $acl$;
COMMIT;
