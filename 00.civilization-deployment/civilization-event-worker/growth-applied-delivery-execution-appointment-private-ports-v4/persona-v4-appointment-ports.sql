-- PersonaOS V4 appointment private ports. Install only as existing storage owner. No LOGIN or membership grant.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='20s';
DO $gate$ DECLARE r text; BEGIN
 IF current_user<>'persona_admin_storage_owner_v1' OR current_setting('persona_admin.v4_appointment_ports_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) THEN RAISE EXCEPTION 'R37C_V4_PORT_INSTALL_DENIED'; END IF;
 FOREACH r IN ARRAY ARRAY['r37c_v4_appointment_prepare','r37c_v4_appointment_execute'] LOOP
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=r AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole(r) OR roleid=to_regrole(r)) THEN RAISE EXCEPTION 'R37C_V4_PORT_ROLE_DENIED'; END IF;
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.require_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='2f9738035ff766b6f9e49dfa0b85d329')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.prepare_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='d49c619a9d9a23caf0992c6d0342c677')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.record_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='0610eacee5422f75daa70067515af764') THEN RAISE EXCEPTION 'R37C_V4_PORT_BASELINE_DENIED'; END IF;
END $gate$;
CREATE FUNCTION persona_admin.assert_v4_appointment_ports() RETURNS void LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$ BEGIN
 IF current_user<>'persona_admin_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.require_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='2f9738035ff766b6f9e49dfa0b85d329')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.prepare_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='d49c619a9d9a23caf0992c6d0342c677')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.record_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='0610eacee5422f75daa70067515af764') THEN RAISE EXCEPTION 'R37C_V4_PORT_DRIFT' USING ERRCODE='42501'; END IF;
END $f$;
CREATE FUNCTION persona_admin.private_v4_appointment_check(e jsonb,s jsonb,b bytea,g bytea,c jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 PERFORM persona_admin.assert_v4_appointment_ports();
 PERFORM persona_admin.require_execution_appointment_v4(e,s,b,g,c); RETURN (e->>'authorizing_event_id')::uuid;
END $f$;
CREATE FUNCTION persona_admin.private_v4_appointment_prepare(e jsonb,s jsonb,b bytea,g bytea,c jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 PERFORM persona_admin.assert_v4_appointment_ports();
 RETURN persona_admin.prepare_execution_appointment_v4(e,s,b,g,c);
END $f$;
CREATE FUNCTION persona_admin.private_v4_appointment_record(e jsonb,s jsonb,b bytea,g bytea,c jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 PERFORM persona_admin.assert_v4_appointment_ports();
 RETURN persona_admin.record_execution_appointment_v4(e,s,b,g,c);
END $f$;
CREATE FUNCTION persona_admin.private_v4_appointment_read_approval(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v jsonb; BEGIN
 PERFORM persona_admin.assert_v4_appointment_ports();
 SELECT jsonb_build_object('approval_ref',a.approval_ref,'event_id',a.event_id,'approved_event',a.approved_event,'signed_envelope',a.signed_envelope,'valid_until_epoch',extract(epoch FROM a.valid_until)::bigint) INTO STRICT v FROM persona_admin.appointment_operation_approval a WHERE a.approval_ref=id AND a.signed_envelope->'body'->>'version'='persona-admin-applied-delivery-execution-appointment-v4';
 RETURN v;
END $f$;
CREATE FUNCTION persona_admin.private_v4_appointment_read_record(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v jsonb; BEGIN
 PERFORM persona_admin.assert_v4_appointment_ports();
 SELECT jsonb_build_object('approval',persona_admin.private_v4_appointment_read_approval(h.approval_ref),'event',to_jsonb(h)-'recorded_at','body',e.body,'canonical_bytes_hex',encode(e.canonical_bytes,'hex'),'signature_hex',encode(e.signature_bytes,'hex'),'subject_operation_key_sha256',e.subject_operation_key_sha256,'signed_sha256',e.signed_sha256) INTO STRICT v FROM persona_admin.appointment_event h JOIN persona_admin.execution_appointment_evidence_v4 e ON e.event_id=h.event_id AND e.approval_ref=h.approval_ref WHERE h.event_id=id;
 RETURN v;
END $f$;
REVOKE ALL ON FUNCTION persona_admin.assert_v4_appointment_ports(),persona_admin.private_v4_appointment_check(jsonb,jsonb,bytea,bytea,jsonb),persona_admin.private_v4_appointment_prepare(jsonb,jsonb,bytea,bytea,jsonb),persona_admin.private_v4_appointment_record(jsonb,jsonb,bytea,bytea,jsonb),persona_admin.private_v4_appointment_read_approval(uuid),persona_admin.private_v4_appointment_read_record(uuid) FROM PUBLIC;
GRANT USAGE ON SCHEMA persona_admin TO r37c_v4_appointment_prepare;
GRANT EXECUTE ON FUNCTION persona_admin.private_v4_appointment_check(jsonb,jsonb,bytea,bytea,jsonb),persona_admin.private_v4_appointment_prepare(jsonb,jsonb,bytea,bytea,jsonb),persona_admin.private_v4_appointment_read_approval(uuid) TO r37c_v4_appointment_prepare;
GRANT USAGE ON SCHEMA persona_admin TO r37c_v4_appointment_execute;
GRANT EXECUTE ON FUNCTION persona_admin.private_v4_appointment_check(jsonb,jsonb,bytea,bytea,jsonb),persona_admin.private_v4_appointment_record(jsonb,jsonb,bytea,bytea,jsonb),persona_admin.private_v4_appointment_read_approval(uuid),persona_admin.private_v4_appointment_read_record(uuid) TO r37c_v4_appointment_execute;
DO $acl$ DECLARE r text; allowed oid[]; BEGIN
 FOREACH r IN ARRAY ARRAY['r37c_v4_appointment_prepare','r37c_v4_appointment_execute'] LOOP
 allowed:=CASE WHEN r='r37c_v4_appointment_prepare' THEN ARRAY['persona_admin.private_v4_appointment_check(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure::oid,'persona_admin.private_v4_appointment_prepare(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure::oid,'persona_admin.private_v4_appointment_read_approval(uuid)'::regprocedure::oid] ELSE ARRAY['persona_admin.private_v4_appointment_check(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure::oid,'persona_admin.private_v4_appointment_record(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure::oid,'persona_admin.private_v4_appointment_read_approval(uuid)'::regprocedure::oid,'persona_admin.private_v4_appointment_read_record(uuid)'::regprocedure::oid] END;
 IF EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='persona_admin'::regnamespace AND c.relkind IN ('r','p','v','m','f','S') AND (CASE WHEN c.relkind='S' THEN has_sequence_privilege(r,c.oid,'USAGE,SELECT,UPDATE') ELSE has_table_privilege(r,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege(r,c.oid,'SELECT,INSERT,UPDATE,REFERENCES') END)) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='persona_admin'::regnamespace AND NOT(p.oid=ANY(allowed)) AND has_function_privilege(r,p.oid,'EXECUTE')) THEN RAISE EXCEPTION 'R37C_V4_PORT_ACL_DENIED'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.oid IN ('persona_admin.assert_v4_appointment_ports()'::regprocedure,'persona_admin.private_v4_appointment_check(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure,'persona_admin.private_v4_appointment_prepare(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure,'persona_admin.private_v4_appointment_record(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure,'persona_admin.private_v4_appointment_read_approval(uuid)'::regprocedure,'persona_admin.private_v4_appointment_read_record(uuid)'::regprocedure) AND x.grantee<>p.proowner AND (x.is_grantable OR NOT(((x.grantee='r37c_v4_appointment_prepare'::regrole AND p.oid IN ('persona_admin.private_v4_appointment_check(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure,'persona_admin.private_v4_appointment_prepare(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure,'persona_admin.private_v4_appointment_read_approval(uuid)'::regprocedure)) OR (x.grantee='r37c_v4_appointment_execute'::regrole AND p.oid IN ('persona_admin.private_v4_appointment_check(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure,'persona_admin.private_v4_appointment_record(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure,'persona_admin.private_v4_appointment_read_approval(uuid)'::regprocedure,'persona_admin.private_v4_appointment_read_record(uuid)'::regprocedure)))))) THEN RAISE EXCEPTION 'R37C_V4_PORT_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
