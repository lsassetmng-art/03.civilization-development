-- Civilization identity/session read only. Account/session locks survive until the Persona outcome.
BEGIN;
SET LOCAL search_path=pg_catalog; SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='25s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('civilization.r37c_a_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_A_CIV_INSTALL_DENIED'; END IF;
 IF to_regrole('r37c_a_civ_reader_v1') IS NOT NULL OR to_regrole('r37c_a_civ_tls_observer_v1') IS NOT NULL OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='civilization_auth_owner' AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.lock_persona_binding_subject_v1(text)') AND proowner=to_regrole('civilization_auth_owner') AND NOT prosecdef AND md5(prosrc)='f19d95779ba047890bae69273d2c6048') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.resolve_persona_binding_v1(text,uuid)') AND proowner=to_regrole('civilization_auth_owner') AND NOT prosecdef AND md5(prosrc)='91eb47edfc349028ab08cffac4610d18') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.revoke_own_persona_binding_v1(text,uuid,uuid)') AND proowner=to_regrole('civilization_auth_owner') AND NOT prosecdef AND md5(prosrc)='6c40b11ad84e0f22b8028607e1570fe2') THEN RAISE EXCEPTION 'R37C_A_CIV_BASELINE_DENIED'; END IF;
END $gate$;
CREATE ROLE r37c_a_civ_reader_v1 NOLOGIN NOINHERIT NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOREPLICATION;
CREATE ROLE r37c_a_civ_tls_observer_v1 NOLOGIN INHERIT NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOREPLICATION;
GRANT pg_read_all_stats TO r37c_a_civ_tls_observer_v1 WITH INHERIT TRUE,SET FALSE,ADMIN FALSE;
GRANT USAGE ON SCHEMA civilization_auth TO r37c_a_civ_tls_observer_v1;
CREATE FUNCTION civilization_auth.a_observe_tls_v1() RETURNS boolean LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ SELECT EXISTS(SELECT 1 FROM pg_catalog.pg_stat_get_activity(pg_catalog.pg_backend_pid()) s WHERE s.ssl IS TRUE) $f$;
ALTER FUNCTION civilization_auth.a_observe_tls_v1() OWNER TO r37c_a_civ_tls_observer_v1;
REVOKE ALL ON FUNCTION civilization_auth.a_observe_tls_v1() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_auth.a_observe_tls_v1() TO civilization_auth_owner;
SET LOCAL ROLE civilization_auth_owner;
CREATE FUNCTION civilization_auth.a_require_reader_v1() RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 IF current_setting('role') IS DISTINCT FROM 'r37c_a_civ_reader_v1' OR current_setting('transaction_isolation')<>'read committed' OR civilization_auth.a_observe_tls_v1() IS DISTINCT FROM true OR NOT EXISTS(SELECT 1 FROM pg_roles l JOIN pg_auth_members m ON m.member=l.oid JOIN pg_roles e ON e.oid=m.roleid WHERE l.rolname=session_user AND l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND e.rolname='r37c_a_civ_reader_v1' AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND m.set_option AND NOT m.inherit_option AND NOT m.admin_option AND (SELECT count(*) FROM pg_auth_members x WHERE x.member=l.oid)=1 AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid)) THEN RAISE EXCEPTION 'R37C_A_CIV_ROLE_DENIED' USING ERRCODE='42501'; END IF;
END $f$;
CREATE FUNCTION civilization_auth.a_actor_v1(ref text,m jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE s record; b uuid; BEGIN
 PERFORM civilization_auth.a_require_reader_v1();
 IF jsonb_typeof(m) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(m))<>5 OR NOT(m ?& ARRAY['binding_id','civilization_id','persona_user_id','civilization_session_id','persona_session_id']) OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.lock_persona_binding_subject_v1(text)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='f19d95779ba047890bae69273d2c6048') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.resolve_persona_binding_v1(text,uuid)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='91eb47edfc349028ab08cffac4610d18') THEN RAISE EXCEPTION 'R37C_A_CIV_ACTOR_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO STRICT s FROM civilization_auth.lock_persona_binding_subject_v1(ref);
 b:=civilization_auth.resolve_persona_binding_v1(ref,(m->>'persona_user_id')::uuid);
 IF b IS DISTINCT FROM (m->>'binding_id')::uuid OR s.cid IS DISTINCT FROM m->>'civilization_id' OR s.sid IS DISTINCT FROM (m->>'civilization_session_id')::uuid THEN RAISE EXCEPTION 'R37C_A_CIV_ACTOR_DENIED' USING ERRCODE='42501'; END IF;
 -- Persona session is verified in Persona DB, not by Civ. Return exact requested identity only after independent Civ checks.
 RETURN jsonb_build_object('binding_id',b,'civilization_id',s.cid,'persona_user_id',(m->>'persona_user_id')::uuid,'civilization_session_id',s.sid,'persona_session_id',(m->>'persona_session_id')::uuid);
END $f$;
CREATE FUNCTION civilization_auth.a_target_v1(m jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE a uuid; b uuid; BEGIN
 PERFORM civilization_auth.a_require_reader_v1();
 IF jsonb_typeof(m) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(m))<>3 OR NOT(m ?& ARRAY['binding_id','civilization_id','persona_user_id']) OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.revoke_own_persona_binding_v1(text,uuid,uuid)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='6c40b11ad84e0f22b8028607e1570fe2') THEN RAISE EXCEPTION 'R37C_A_CIV_TARGET_DENIED' USING ERRCODE='42501'; END IF;
 SELECT x.account_id INTO a FROM civilization_auth.account x JOIN civilization_auth.persona_identity_binding y ON y.account_id=x.account_id WHERE y.binding_id=(m->>'binding_id')::uuid AND y.civilization_id=m->>'civilization_id' AND y.persona_user_id=(m->>'persona_user_id')::uuid AND x.account_status='active' FOR NO KEY UPDATE OF x;
 IF NOT FOUND THEN RAISE EXCEPTION 'R37C_A_CIV_TARGET_DENIED' USING ERRCODE='42501'; END IF;
 SELECT y.binding_id INTO b FROM civilization_auth.persona_identity_binding y WHERE y.account_id=a AND y.binding_id=(m->>'binding_id')::uuid AND y.civilization_id=m->>'civilization_id' AND y.persona_user_id=(m->>'persona_user_id')::uuid AND NOT EXISTS(SELECT 1 FROM civilization_auth.persona_identity_binding_revocation r WHERE r.binding_id=y.binding_id);
 IF b IS NULL THEN RAISE EXCEPTION 'R37C_A_CIV_TARGET_DENIED' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('binding_id',b,'civilization_id',m->>'civilization_id','persona_user_id',(m->>'persona_user_id')::uuid);
END $f$;
-- Revocation cannot be blocked by a disabled target; exact immutable identity is still required.
CREATE FUNCTION civilization_auth.a_revocation_target_v1(m jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE b uuid; BEGIN
 PERFORM civilization_auth.a_require_reader_v1();
 IF jsonb_typeof(m) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(m))<>3 OR NOT(m ?& ARRAY['binding_id','civilization_id','persona_user_id']) THEN RAISE EXCEPTION 'R37C_A_CIV_REVOCATION_TARGET_DENIED' USING ERRCODE='42501'; END IF;
 SELECT y.binding_id INTO b FROM civilization_auth.persona_identity_binding y WHERE y.binding_id=(m->>'binding_id')::uuid AND y.civilization_id=m->>'civilization_id' AND y.persona_user_id=(m->>'persona_user_id')::uuid;
 IF b IS NULL THEN RAISE EXCEPTION 'R37C_A_CIV_REVOCATION_TARGET_DENIED' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('binding_id',b,'civilization_id',m->>'civilization_id','persona_user_id',(m->>'persona_user_id')::uuid);
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.a_require_reader_v1(),civilization_auth.a_actor_v1(text,jsonb),civilization_auth.a_target_v1(jsonb),civilization_auth.a_revocation_target_v1(jsonb) FROM PUBLIC,civilization_auth_runtime;
GRANT USAGE ON SCHEMA civilization_auth TO r37c_a_civ_reader_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.a_actor_v1(text,jsonb),civilization_auth.a_target_v1(jsonb),civilization_auth.a_revocation_target_v1(jsonb) TO r37c_a_civ_reader_v1;
RESET ROLE;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='civilization_auth'::regnamespace AND c.relkind IN('r','p','v','m') AND (has_table_privilege('r37c_a_civ_reader_v1',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege('r37c_a_civ_reader_v1',c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='civilization_auth'::regnamespace AND p.oid NOT IN('civilization_auth.a_actor_v1(text,jsonb)'::regprocedure,'civilization_auth.a_target_v1(jsonb)'::regprocedure,'civilization_auth.a_revocation_target_v1(jsonb)'::regprocedure) AND has_function_privilege('r37c_a_civ_reader_v1',p.oid,'EXECUTE')) OR pg_has_role('r37c_a_civ_reader_v1','civilization_auth_owner','MEMBER') OR pg_has_role('r37c_a_civ_reader_v1','pg_read_all_stats','MEMBER') THEN RAISE EXCEPTION 'R37C_A_CIV_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
