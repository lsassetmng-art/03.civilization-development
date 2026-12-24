-- Owner-only V4 key read. New helper, not a runtime authorization or SQL writer.
-- Must be composed in the SAME Persona TX before any appointment lock or write.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='25s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('personaos.r37c_b_key_read_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_B_READ_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='persona_r37c_key_storage_owner_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=to_regrole('persona_r37c_key_storage_owner_v1') OR member=to_regrole('persona_r37c_key_storage_owner_v1')) THEN RAISE EXCEPTION 'R37C_B_READ_OWNER_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.read_storage_evidence_v1(text,uuid)') AND proowner=to_regrole('persona_r37c_key_storage_owner_v1') AND NOT prosecdef AND md5(prosrc)='d410ee7d477ad6b40914bf14676ded23') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_control.require_pin_v1(text,text)') AND proowner=to_regrole('r37c_a_control_owner_v1') AND prosecdef AND md5(prosrc)='f82463fac95245f560a21445eecdac5b') THEN RAISE EXCEPTION 'R37C_B_READ_BASELINE_DENIED'; END IF;
END $gate$;
SET LOCAL ROLE persona_r37c_key_storage_owner_v1;
CREATE FUNCTION persona_r37c_keys.read_v4_key_boundary_v1(dep text,manifest text,fp text,purpose_code text,role_name text,bid uuid,cid text,uid uuid,historical boolean) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE b persona_r37c_keys.key_binding%ROWTYPE; k personaos.signing_key_registry%ROWTYPE; v persona_r37c_keys.binding_revocation%ROWTYPE; ev jsonb; now_epoch bigint;
BEGIN
 IF current_user<>'persona_r37c_key_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR coalesce(dep,'') !~ '^[A-Za-z0-9._:-]{1,128}$' OR coalesce(manifest,'') !~ '^[0-9a-f]{64}$' OR coalesce(fp,'') !~ '^[0-9a-f]{64}$' OR bid IS NULL OR uid IS NULL OR cid IS NULL OR historical IS NULL OR NOT coalesce((purpose_code='appointment_management' AND role_name='appointment_admin' AND NOT historical) OR (purpose_code='execution_operation' AND role_name IN ('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor')),false) THEN RAISE EXCEPTION 'R37C_B_READ_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.read_storage_evidence_v1(text,uuid)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='d410ee7d477ad6b40914bf14676ded23') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_control.require_pin_v1(text,text)') AND proowner=to_regrole('r37c_a_control_owner_v1') AND prosecdef AND md5(prosrc)='f82463fac95245f560a21445eecdac5b') THEN RAISE EXCEPTION 'R37C_B_READ_DRIFT'; END IF;
 IF persona_r37c_control.require_pin_v1(dep,manifest) IS DISTINCT FROM true THEN RAISE EXCEPTION 'R37C_B_READ_STOPPED'; END IF;
 SELECT * INTO STRICT b FROM persona_r37c_keys.key_binding x WHERE x.spki_sha256=fp AND x.deployment=dep AND x.purpose=purpose_code AND x.role_code=role_name AND x.binding_id=bid AND x.civilization_id=cid AND x.persona_user_id=uid;
 SELECT * INTO STRICT k FROM personaos.signing_key_registry x WHERE x.signing_key_id=b.signing_key_id FOR UPDATE;
 SELECT * INTO v FROM persona_r37c_keys.binding_revocation x WHERE x.key_binding_id=b.key_binding_id;
 IF v.revocation_id IS NOT NULL THEN
  IF NOT historical THEN RAISE EXCEPTION 'R37C_B_READ_REVOKED'; END IF;
  ev:=persona_r37c_keys.read_storage_evidence_v1('revoke',v.revocation_id);
 ELSE
  ev:=persona_r37c_keys.read_storage_evidence_v1('enroll',b.enrollment_id);
 END IF;
 IF ev->>'enrollment_evidence_sha256' IS DISTINCT FROM b.enrollment_evidence_sha256 OR ev->>'spki_sha256' IS DISTINCT FROM fp OR ev->>'key_binding_id' IS DISTINCT FROM b.key_binding_id::text THEN RAISE EXCEPTION 'R37C_B_READ_EVIDENCE'; END IF;
 now_epoch:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF b.valid_from_epoch>now_epoch OR (NOT historical AND b.valid_until_epoch<=now_epoch) THEN RAISE EXCEPTION 'R37C_B_READ_EXPIRED'; END IF;
 RETURN jsonb_build_object('registry',jsonb_build_object('signing_key_id',k.signing_key_id,'alg',k.alg,'public_key_base64',k.public_key_base64,'is_enabled',k.is_enabled,'is_active',k.is_active,'is_revoked',k.is_revoked,'revoked_at',k.revoked_at),'binding',to_jsonb(b)-ARRAY['enrollment_id','recorded_at'],'binding_revocation_exists',ev->'binding_revoked','registry_revocation_exists',ev->'registry_revocation_exists');
END $f$;
REVOKE ALL ON FUNCTION persona_r37c_keys.read_v4_key_boundary_v1(text,text,text,text,text,uuid,text,uuid,boolean) FROM PUBLIC,anon,authenticated,service_role;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='persona_r37c_keys.read_v4_key_boundary_v1(text,text,text,text,text,uuid,text,uuid,boolean)'::regprocedure AND a.grantee<>current_user::regrole) THEN RAISE EXCEPTION 'R37C_B_READ_ACL_DENIED'; END IF;
END $acl$;
RESET ROLE;
COMMIT;
