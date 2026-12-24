-- Package B. Explicit isolated migration; requires A R2 and frozen V4 storage and B key read in same Persona DB.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='25s';
DO $gate$ DECLARE r text; f record; BEGIN
 IF current_user<>'postgres' OR current_user<>session_user OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('personaos.r37c_b_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_B_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 FOREACH r IN ARRAY ARRAY['persona_admin_storage_owner_v1','persona_r37c_key_storage_owner_v1'] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=r AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=to_regrole(r) OR member=to_regrole(r)) THEN RAISE EXCEPTION 'R37C_B_OWNER_DENIED'; END IF;
 END LOOP;
 FOR f IN SELECT * FROM (VALUES
 ('persona_admin.require_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)','persona_admin_storage_owner_v1','2f9738035ff766b6f9e49dfa0b85d329',false),
 ('persona_admin.prepare_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)','persona_admin_storage_owner_v1','d49c619a9d9a23caf0992c6d0342c677',false),
 ('persona_admin.record_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)','persona_admin_storage_owner_v1','0610eacee5422f75daa70067515af764',false),
 ('persona_r37c_keys.read_v4_key_boundary_v1(text,text,text,text,text,uuid,text,uuid,boolean)','persona_r37c_key_storage_owner_v1','092a3c7b39596eee0d277487c4c31aa7',false),
 ('persona_r37c_management.observe_self_tls_v2()','r37c_tls_observer_v1','08d193bcee8037992eeb65f29b1c0e63',true)
 ) v(sig,owner,h,def) LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(f.sig) AND p.proowner=to_regrole(f.owner) AND p.prosecdef=f.def AND md5(p.prosrc)=f.h) THEN RAISE EXCEPTION 'R37C_B_BASELINE_DENIED: %',f.sig; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid IN(to_regprocedure('persona_admin.private_v4_appointment_prepare(jsonb,jsonb,bytea,bytea,jsonb)'),to_regprocedure('persona_admin.private_v4_appointment_record(jsonb,jsonb,bytea,bytea,jsonb)'))) THEN RAISE EXCEPTION 'R37C_B_LEGACY_PORT_PRESENT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='persona_admin.execution_appointment_evidence_v4'::regclass AND conname='execution_appointment_evidence_v4_event_id_fkey' AND contype='f' AND condeferrable AND condeferred AND convalidated) THEN RAISE EXCEPTION 'R37C_B_FK_BASELINE_DENIED'; END IF;
END $gate$;
CREATE ROLE r37c_b_prepare_v1 NOLOGIN NOINHERIT NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOREPLICATION;
CREATE ROLE r37c_b_execute_v1 NOLOGIN NOINHERIT NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOREPLICATION;
GRANT USAGE ON SCHEMA persona_r37c_keys,persona_r37c_management TO persona_admin_storage_owner_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_management.observe_self_tls_v2() TO persona_admin_storage_owner_v1;
SET LOCAL ROLE persona_r37c_key_storage_owner_v1;
-- Cross-owner bridge has no runtime grant, does not add any new key truth.
CREATE FUNCTION persona_r37c_keys.b_read_pair_v1(b jsonb,pin text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE m jsonb; s jsonb; BEGIN
 IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR octet_length(b::text)>8192 OR b->>'version' IS DISTINCT FROM 'persona-admin-applied-delivery-execution-appointment-v4' OR coalesce(b->>'event_kind','') NOT IN ('appoint','revoke') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.read_v4_key_boundary_v1(text,text,text,text,text,uuid,text,uuid,boolean)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='092a3c7b39596eee0d277487c4c31aa7') THEN RAISE EXCEPTION 'R37C_B_PAIR_DENIED' USING ERRCODE='42501'; END IF;
 m:=persona_r37c_keys.read_v4_key_boundary_v1(b->>'deployment',pin,b->>'key_sha256','appointment_management','appointment_admin',(b->>'actor_binding_id')::uuid,b->>'actor_civilization_id',(b->>'actor_persona_user_id')::uuid,false);
 s:=persona_r37c_keys.read_v4_key_boundary_v1(b->>'deployment',pin,b->>'subject_operation_key_sha256','execution_operation',b->>'role_code',(b->>'subject_binding_id')::uuid,b->>'subject_civilization_id',(b->>'subject_persona_user_id')::uuid,b->>'event_kind'='revoke');
 IF m IS NULL OR s IS NULL OR m->'binding'->>'key_binding_id' IS NOT DISTINCT FROM s->'binding'->>'key_binding_id' OR m->'binding'->>'spki_sha256' IS NOT DISTINCT FROM s->'binding'->>'spki_sha256' THEN RAISE EXCEPTION 'R37C_B_PAIR_DENIED' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('management',m,'subject',s);
END $f$;
REVOKE ALL ON FUNCTION persona_r37c_keys.b_read_pair_v1(jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION persona_r37c_keys.b_read_pair_v1(jsonb,text) TO persona_admin_storage_owner_v1;
RESET ROLE;
SET LOCAL ROLE persona_admin_storage_owner_v1;
CREATE FUNCTION persona_admin.b_require_role_v1(cap text) RETURNS void LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$ BEGIN
 IF current_user<>'persona_admin_storage_owner_v1' OR cap NOT IN ('r37c_b_prepare_v1','r37c_b_execute_v1') OR current_setting('role') IS DISTINCT FROM cap OR current_setting('transaction_isolation')<>'read committed' OR persona_r37c_management.observe_self_tls_v2() IS DISTINCT FROM true OR NOT EXISTS(SELECT 1 FROM pg_roles l JOIN pg_auth_members m ON m.member=l.oid JOIN pg_roles e ON e.oid=m.roleid WHERE l.rolname=session_user AND l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND e.rolname=cap AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND m.set_option AND NOT m.inherit_option AND NOT m.admin_option AND (SELECT count(*) FROM pg_auth_members x WHERE x.member=l.oid)=1 AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid)) THEN RAISE EXCEPTION 'R37C_B_ROLE_DENIED' USING ERRCODE='42501'; END IF;
END $f$;
CREATE FUNCTION persona_admin.b_checked_v1(e jsonb,s jsonb,b bytea,g bytea,c jsonb,pin text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE k jsonb; original jsonb; body jsonb:=s->'body'; BEGIN
 PERFORM persona_admin.b_require_role_v1(current_setting('role'));
 -- Lock order: lifecycle -> existing session -> appointment -> Civilization, which is held by service.
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.require_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='2f9738035ff766b6f9e49dfa0b85d329') THEN RAISE EXCEPTION 'R37C_B_STORAGE_DRIFT'; END IF;
 k:=persona_r37c_keys.b_read_pair_v1(body,pin);
 PERFORM persona_admin.require_execution_appointment_v4(e,s,b,g,c);
 IF body->>'event_kind'='revoke' THEN
  SELECT jsonb_build_object('event_id',h.event_id,'event_kind',h.event_kind,'deployment',x.body->>'deployment','role_code',h.role_code,'subject_binding_id',h.subject_binding_id,'subject_civilization_id',h.subject_civilization_id,'subject_persona_user_id',h.subject_persona_user_id,'subject_operation_key_sha256',x.subject_operation_key_sha256) INTO STRICT original FROM persona_admin.appointment_event h JOIN persona_admin.execution_appointment_evidence_v4 x ON x.event_id=h.event_id AND x.approval_ref=h.approval_ref WHERE h.event_id=(body->>'revokes_event_id')::uuid AND h.event_kind='appoint' AND h.role_code=body->>'role_code' AND h.subject_binding_id=(body->>'subject_binding_id')::uuid AND h.subject_civilization_id=body->>'subject_civilization_id' AND h.subject_persona_user_id=(body->>'subject_persona_user_id')::uuid AND x.body->>'deployment'=body->>'deployment' AND x.subject_operation_key_sha256=body->>'subject_operation_key_sha256';
 END IF;
 RETURN jsonb_build_object('authorizing_event_id',e->>'authorizing_event_id','keys',k||jsonb_build_object('original_appointment',original));
END $f$;
CREATE FUNCTION persona_admin.b_check_v1(e jsonb,s jsonb,b bytea,g bytea,c jsonb,pin text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 RETURN persona_admin.b_checked_v1(e,s,b,g,c,pin);
END $f$;
CREATE FUNCTION persona_admin.b_prepare_v1(e jsonb,s jsonb,b bytea,g bytea,c jsonb,pin text) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 PERFORM persona_admin.b_require_role_v1('r37c_b_prepare_v1'); PERFORM persona_admin.b_checked_v1(e,s,b,g,c,pin);
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.prepare_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='d49c619a9d9a23caf0992c6d0342c677') THEN RAISE EXCEPTION 'R37C_B_STORAGE_DRIFT'; END IF;
 RETURN persona_admin.prepare_execution_appointment_v4(e,s,b,g,c);
END $f$;
CREATE FUNCTION persona_admin.b_record_v1(e jsonb,s jsonb,b bytea,g bytea,c jsonb,pin text) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v uuid; BEGIN
 PERFORM persona_admin.b_require_role_v1('r37c_b_execute_v1'); PERFORM persona_admin.b_checked_v1(e,s,b,g,c,pin);
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.record_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='0610eacee5422f75daa70067515af764') THEN RAISE EXCEPTION 'R37C_B_STORAGE_DRIFT'; END IF;
 v:=persona_admin.record_execution_appointment_v4(e,s,b,g,c);
 SET CONSTRAINTS persona_admin.execution_appointment_evidence_v4_event_id_fkey IMMEDIATE;
 RETURN v;
END $f$;
CREATE FUNCTION persona_admin.b_read_approval_v1(e jsonb,s jsonb,b bytea,g bytea,c jsonb,pin text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v jsonb; BEGIN
 PERFORM persona_admin.b_checked_v1(e,s,b,g,c,pin);
 SELECT jsonb_build_object('approval_ref',a.approval_ref,'event_id',a.event_id,'approved_event',a.approved_event,'signed_envelope',a.signed_envelope,'valid_until_epoch',extract(epoch FROM a.valid_until)::bigint) INTO STRICT v FROM persona_admin.appointment_operation_approval a WHERE a.approval_ref=(e->>'approval_ref')::uuid AND a.approved_event=e AND a.signed_envelope=s;
 RETURN v;
END $f$;
CREATE FUNCTION persona_admin.b_read_record_v1(e jsonb,s jsonb,b bytea,g bytea,c jsonb,pin text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v jsonb; BEGIN
 PERFORM persona_admin.b_require_role_v1('r37c_b_execute_v1');
 SELECT jsonb_build_object('approval',persona_admin.b_read_approval_v1(e,s,b,g,c,pin),'event',to_jsonb(h)-'recorded_at','body',x.body,'canonical_bytes_hex',encode(x.canonical_bytes,'hex'),'signature_hex',encode(x.signature_bytes,'hex'),'subject_operation_key_sha256',x.subject_operation_key_sha256,'signed_sha256',x.signed_sha256) INTO STRICT v FROM persona_admin.appointment_event h JOIN persona_admin.execution_appointment_evidence_v4 x ON x.event_id=h.event_id AND x.approval_ref=h.approval_ref WHERE h.event_id=(e->>'event_id')::uuid AND (to_jsonb(h)-'recorded_at')=e AND x.body=s->'body' AND x.canonical_bytes=b AND x.signature_bytes=g;
 RETURN v;
END $f$;
REVOKE ALL ON FUNCTION persona_admin.b_require_role_v1(text),persona_admin.b_checked_v1(jsonb,jsonb,bytea,bytea,jsonb,text),persona_admin.b_check_v1(jsonb,jsonb,bytea,bytea,jsonb,text),persona_admin.b_prepare_v1(jsonb,jsonb,bytea,bytea,jsonb,text),persona_admin.b_record_v1(jsonb,jsonb,bytea,bytea,jsonb,text),persona_admin.b_read_approval_v1(jsonb,jsonb,bytea,bytea,jsonb,text),persona_admin.b_read_record_v1(jsonb,jsonb,bytea,bytea,jsonb,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA persona_admin TO r37c_b_prepare_v1,r37c_b_execute_v1;
GRANT EXECUTE ON FUNCTION persona_admin.b_check_v1(jsonb,jsonb,bytea,bytea,jsonb,text),persona_admin.b_read_approval_v1(jsonb,jsonb,bytea,bytea,jsonb,text) TO r37c_b_prepare_v1,r37c_b_execute_v1;
GRANT EXECUTE ON FUNCTION persona_admin.b_prepare_v1(jsonb,jsonb,bytea,bytea,jsonb,text) TO r37c_b_prepare_v1;
GRANT EXECUTE ON FUNCTION persona_admin.b_record_v1(jsonb,jsonb,bytea,bytea,jsonb,text),persona_admin.b_read_record_v1(jsonb,jsonb,bytea,bytea,jsonb,text) TO r37c_b_execute_v1;
RESET ROLE;
DO $acl$ DECLARE r text; allowed oid[]; BEGIN
 FOREACH r IN ARRAY ARRAY['r37c_b_prepare_v1','r37c_b_execute_v1'] LOOP
  allowed:=ARRAY['persona_admin.b_check_v1(jsonb,jsonb,bytea,bytea,jsonb,text)'::regprocedure::oid,'persona_admin.b_read_approval_v1(jsonb,jsonb,bytea,bytea,jsonb,text)'::regprocedure::oid] || CASE WHEN r='r37c_b_prepare_v1' THEN ARRAY['persona_admin.b_prepare_v1(jsonb,jsonb,bytea,bytea,jsonb,text)'::regprocedure::oid] ELSE ARRAY['persona_admin.b_record_v1(jsonb,jsonb,bytea,bytea,jsonb,text)'::regprocedure::oid,'persona_admin.b_read_record_v1(jsonb,jsonb,bytea,bytea,jsonb,text)'::regprocedure::oid] END;
  IF EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN('persona_admin','persona_r37c_keys','persona_r37c_management','persona_r37c_control','auth','personaos') AND c.relkind IN('r','p','v','m','f','S') AND CASE WHEN c.relkind='S' THEN has_sequence_privilege(r,c.oid,'USAGE,SELECT,UPDATE') ELSE has_table_privilege(r,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege(r,c.oid,'SELECT,INSERT,UPDATE,REFERENCES') END) OR EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN('persona_admin','persona_r37c_keys','persona_r37c_management','persona_r37c_control','integration','auth') AND NOT(p.oid=ANY(allowed)) AND has_function_privilege(r,p.oid,'EXECUTE') AND has_schema_privilege(r,n.oid,'USAGE')) THEN RAISE EXCEPTION 'R37C_B_ACL_DENIED'; END IF;
 END LOOP;
END $acl$;
DO $exact_acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE ((n.nspname='persona_admin' AND p.proname IN('b_require_role_v1','b_checked_v1','b_check_v1','b_prepare_v1','b_record_v1','b_read_approval_v1','b_read_record_v1')) OR (n.nspname='persona_r37c_keys' AND p.proname='b_read_pair_v1')) AND a.grantee<>p.proowner AND (a.is_grantable OR NOT((n.nspname='persona_r37c_keys' AND p.proname='b_read_pair_v1' AND a.grantee='persona_admin_storage_owner_v1'::regrole) OR (n.nspname='persona_admin' AND ((a.grantee='r37c_b_prepare_v1'::regrole AND p.proname IN('b_check_v1','b_prepare_v1','b_read_approval_v1')) OR (a.grantee='r37c_b_execute_v1'::regrole AND p.proname IN('b_check_v1','b_record_v1','b_read_approval_v1','b_read_record_v1'))))))) THEN RAISE EXCEPTION 'R37C_B_UNEXPECTED_GRANT'; END IF;
END $exact_acl$;
COMMIT;
