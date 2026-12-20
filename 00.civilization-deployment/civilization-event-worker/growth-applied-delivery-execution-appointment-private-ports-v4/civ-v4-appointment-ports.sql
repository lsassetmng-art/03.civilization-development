-- CivilizationOS V4 binding read/lock ports; no mutation or login creation.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='20s';
DO $gate$ DECLARE r text; BEGIN
 IF current_user<>'civilization_auth_owner' OR current_setting('civilization.v4_appointment_ports_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) THEN RAISE EXCEPTION 'R37C_V4_PORT_INSTALL_DENIED'; END IF;
 FOREACH r IN ARRAY ARRAY['r37c_v4_civ_prepare','r37c_v4_civ_execute'] LOOP
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=r AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole(r) OR roleid=to_regrole(r)) THEN RAISE EXCEPTION 'R37C_V4_PORT_ROLE_DENIED'; END IF;
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.lock_persona_binding_subject_v1(text)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='f19d95779ba047890bae69273d2c6048')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.resolve_persona_binding_v1(text,uuid)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='91eb47edfc349028ab08cffac4610d18') THEN RAISE EXCEPTION 'R37C_V4_PORT_BASELINE_DENIED'; END IF;
END $gate$;
CREATE FUNCTION civilization_auth.assert_v4_appointment_subject(b jsonb) RETURNS void LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$ BEGIN
 IF current_user<>'civilization_auth_owner' OR current_setting('transaction_isolation')<>'read committed' OR jsonb_typeof(b) IS DISTINCT FROM 'object' OR octet_length(b::text)>8192 OR b->>'version' IS DISTINCT FROM 'persona-admin-applied-delivery-execution-appointment-v4' OR coalesce(b->>'role_code','') NOT IN ('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor') OR coalesce(b->>'event_kind','') NOT IN ('appoint','revoke') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.lock_persona_binding_subject_v1(text)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='f19d95779ba047890bae69273d2c6048')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.resolve_persona_binding_v1(text,uuid)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='91eb47edfc349028ab08cffac4610d18') THEN RAISE EXCEPTION 'R37C_V4_CIV_DENIED' USING ERRCODE='42501'; END IF;
END $f$;
CREATE FUNCTION civilization_auth.private_v4_appointment_actor(ref text,b jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE s record; v uuid; BEGIN
 PERFORM civilization_auth.assert_v4_appointment_subject(b);
 IF coalesce(ref,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37C_V4_CIV_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO STRICT s FROM civilization_auth.lock_persona_binding_subject_v1(ref);
 v:=civilization_auth.resolve_persona_binding_v1(ref,(b->>'actor_persona_user_id')::uuid);
 IF v IS NULL OR v IS DISTINCT FROM (b->>'actor_binding_id')::uuid OR s.cid IS DISTINCT FROM b->>'actor_civilization_id' OR s.sid IS DISTINCT FROM (b->>'actor_civilization_session_id')::uuid THEN RAISE EXCEPTION 'R37C_V4_CIV_DENIED' USING ERRCODE='42501'; END IF;
 RETURN v;
END $f$;
CREATE FUNCTION civilization_auth.private_v4_appointment_target(b jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v uuid; BEGIN
 PERFORM civilization_auth.assert_v4_appointment_subject(b);
 SELECT x.binding_id INTO STRICT v FROM civilization_auth.account a JOIN civilization_auth.persona_identity_binding x ON x.account_id=a.account_id WHERE x.binding_id=(b->>'subject_binding_id')::uuid AND x.civilization_id=b->>'subject_civilization_id' AND x.persona_user_id=(b->>'subject_persona_user_id')::uuid AND a.account_status='active' FOR NO KEY UPDATE OF a;
 IF v IS NULL OR EXISTS(SELECT 1 FROM civilization_auth.persona_identity_binding_revocation WHERE binding_id=v) THEN RAISE EXCEPTION 'R37C_V4_TARGET_DENIED' USING ERRCODE='42501'; END IF;
 RETURN v;
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.assert_v4_appointment_subject(jsonb),civilization_auth.private_v4_appointment_actor(text,jsonb),civilization_auth.private_v4_appointment_target(jsonb) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth TO r37c_v4_civ_prepare;
GRANT EXECUTE ON FUNCTION civilization_auth.private_v4_appointment_actor(text,jsonb),civilization_auth.private_v4_appointment_target(jsonb) TO r37c_v4_civ_prepare;
GRANT USAGE ON SCHEMA civilization_auth TO r37c_v4_civ_execute;
GRANT EXECUTE ON FUNCTION civilization_auth.private_v4_appointment_actor(text,jsonb),civilization_auth.private_v4_appointment_target(jsonb) TO r37c_v4_civ_execute;
DO $acl$ DECLARE r text; allowed oid[]; BEGIN
 FOREACH r IN ARRAY ARRAY['r37c_v4_civ_prepare','r37c_v4_civ_execute'] LOOP
 allowed:=CASE WHEN r='r37c_v4_civ_prepare' THEN ARRAY['civilization_auth.private_v4_appointment_actor(text,jsonb)'::regprocedure::oid,'civilization_auth.private_v4_appointment_target(jsonb)'::regprocedure::oid] ELSE ARRAY['civilization_auth.private_v4_appointment_actor(text,jsonb)'::regprocedure::oid,'civilization_auth.private_v4_appointment_target(jsonb)'::regprocedure::oid] END;
 IF EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='civilization_auth'::regnamespace AND c.relkind IN ('r','p','v','m','f','S') AND (CASE WHEN c.relkind='S' THEN has_sequence_privilege(r,c.oid,'USAGE,SELECT,UPDATE') ELSE has_table_privilege(r,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege(r,c.oid,'SELECT,INSERT,UPDATE,REFERENCES') END)) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='civilization_auth'::regnamespace AND NOT(p.oid=ANY(allowed)) AND has_function_privilege(r,p.oid,'EXECUTE')) THEN RAISE EXCEPTION 'R37C_V4_PORT_ACL_DENIED'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.oid IN ('civilization_auth.assert_v4_appointment_subject(jsonb)'::regprocedure,'civilization_auth.private_v4_appointment_actor(text,jsonb)'::regprocedure,'civilization_auth.private_v4_appointment_target(jsonb)'::regprocedure) AND x.grantee<>p.proowner AND (x.is_grantable OR NOT(((x.grantee='r37c_v4_civ_prepare'::regrole AND p.oid IN ('civilization_auth.private_v4_appointment_actor(text,jsonb)'::regprocedure,'civilization_auth.private_v4_appointment_target(jsonb)'::regprocedure)) OR (x.grantee='r37c_v4_civ_execute'::regrole AND p.oid IN ('civilization_auth.private_v4_appointment_actor(text,jsonb)'::regprocedure,'civilization_auth.private_v4_appointment_target(jsonb)'::regprocedure)))))) THEN RAISE EXCEPTION 'R37C_V4_PORT_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
