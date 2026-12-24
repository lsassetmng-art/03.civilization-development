-- R2 isolated repair: exact original body pin; no grant or table changes.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='25s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR current_user<>session_user OR current_database()<>'r37c_registry_fixture' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('transaction_isolation')<>'read committed' OR current_setting('personaos.r37c_b_revocation_fix_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_B_R2_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.b_checked_v1(jsonb,jsonb,bytea,bytea,jsonb,text)') AND proowner=to_regrole('persona_admin_storage_owner_v1') AND NOT prosecdef AND provolatile='v' AND md5(prosrc)='6e25f851898cb507f6125cc338bd2861') OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='persona_admin_storage_owner_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=to_regrole('persona_admin_storage_owner_v1') OR member=to_regrole('persona_admin_storage_owner_v1')) THEN RAISE EXCEPTION 'R37C_B_R2_BASELINE_DENIED'; END IF;
END $gate$;
SET LOCAL ROLE persona_admin_storage_owner_v1;
CREATE OR REPLACE FUNCTION persona_admin.b_checked_v1(e jsonb,s jsonb,b bytea,g bytea,c jsonb,pin text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE k jsonb; original jsonb; v_signed_body jsonb:=s->'body'; BEGIN
 PERFORM persona_admin.b_require_role_v1(current_setting('role'));
 -- Lock order: lifecycle -> existing session -> appointment -> Civilization, which is held by service.
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.require_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='2f9738035ff766b6f9e49dfa0b85d329') THEN RAISE EXCEPTION 'R37C_B_STORAGE_DRIFT'; END IF;
 k:=persona_r37c_keys.b_read_pair_v1(v_signed_body,pin);
 PERFORM persona_admin.require_execution_appointment_v4(e,s,b,g,c);
 IF v_signed_body->>'event_kind'='revoke' THEN
  SELECT jsonb_build_object('event_id',h.event_id,'event_kind',h.event_kind,'deployment',x.body->>'deployment','role_code',h.role_code,'subject_binding_id',h.subject_binding_id,'subject_civilization_id',h.subject_civilization_id,'subject_persona_user_id',h.subject_persona_user_id,'subject_operation_key_sha256',x.subject_operation_key_sha256) INTO STRICT original FROM persona_admin.appointment_event h JOIN persona_admin.execution_appointment_evidence_v4 x ON x.event_id=h.event_id AND x.approval_ref=h.approval_ref WHERE h.event_id=(v_signed_body->>'revokes_event_id')::uuid AND h.event_kind='appoint' AND h.role_code=v_signed_body->>'role_code' AND h.subject_binding_id=(v_signed_body->>'subject_binding_id')::uuid AND h.subject_civilization_id=v_signed_body->>'subject_civilization_id' AND h.subject_persona_user_id=(v_signed_body->>'subject_persona_user_id')::uuid AND x.body->>'deployment'=v_signed_body->>'deployment' AND x.subject_operation_key_sha256=v_signed_body->>'subject_operation_key_sha256';
 END IF;
 RETURN jsonb_build_object('authorizing_event_id',e->>'authorizing_event_id','keys',k||jsonb_build_object('original_appointment',original));
END $f$;
RESET ROLE;
DO $verify$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.b_checked_v1(jsonb,jsonb,bytea,bytea,jsonb,text)') AND proowner=to_regrole('persona_admin_storage_owner_v1') AND NOT prosecdef AND provolatile='v' AND md5(prosrc)='aa8ea02f4ab872d61c02fcba2563d3f1') OR EXISTS(SELECT 1 FROM pg_proc q CROSS JOIN LATERAL aclexplode(coalesce(q.proacl,acldefault('f',q.proowner))) a WHERE q.oid=to_regprocedure('persona_admin.b_checked_v1(jsonb,jsonb,bytea,bytea,jsonb,text)') AND a.grantee<>q.proowner) THEN RAISE EXCEPTION 'R37C_B_R2_VERIFY_DENIED'; END IF;
END $verify$;
COMMIT;
