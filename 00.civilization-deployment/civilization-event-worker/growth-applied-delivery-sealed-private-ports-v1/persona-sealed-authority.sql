-- PersonaOS appointment/session bridge; install as persona_admin_storage_owner_v1.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='20s';
DO $g$ BEGIN
 IF current_user<>'persona_admin_storage_owner_v1' OR current_setting('persona_admin.sealed_authority_install_approved',true) IS DISTINCT FROM 'yes'
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='persona_applied_delivery_storage_owner_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member='persona_applied_delivery_storage_owner_v1'::regrole OR roleid='persona_applied_delivery_storage_owner_v1'::regrole)
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.find_applied_delivery_appointment_v3(uuid,text,uuid,text)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='32a26c43ab78192333a373a1ac525739')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('integration.private_verify_persona_session_v1(jsonb)') AND prosecdef AND md5(prosrc)='375ba4ac3b8b9a4c316602b538b81972') THEN RAISE EXCEPTION 'R37B_PERSONA_INSTALL_DENIED'; END IF;
END $g$;
CREATE FUNCTION persona_admin.private_sealed_authority_v1(b jsonb,c jsonb,r jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE u uuid; a uuid; ra uuid; op text; epoch bigint;
BEGIN
 IF current_user<>'persona_admin_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed'
 OR jsonb_typeof(b) IS DISTINCT FROM 'object' OR octet_length(b::text)>16384 OR coalesce(b->>'seal_validation_sha256','') !~ '^[0-9a-f]{64}$'
 OR jsonb_typeof(c) IS DISTINCT FROM 'object' OR octet_length(c::text)>4096 OR c->>'aal' IS DISTINCT FROM 'aal2' OR c->>'sub' IS DISTINCT FROM b->>'actor_persona_user_id' OR c->>'session_id' IS DISTINCT FROM b->>'actor_persona_session_id'
 OR coalesce(b->>'issued_at','') !~ '^[0-9]{1,12}$' OR coalesce(b->>'expires_at','') !~ '^[0-9]{1,12}$' THEN RAISE EXCEPTION 'R37B_PERSONA_AUTH_DENIED' USING ERRCODE='42501'; END IF;
 epoch:=floor(extract(epoch FROM clock_timestamp()));
 IF (b->>'issued_at')::bigint>epoch OR (b->>'expires_at')::bigint<=epoch OR (b->>'expires_at')::bigint-(b->>'issued_at')::bigint NOT BETWEEN 1 AND 120 THEN RAISE EXCEPTION 'R37B_PERSONA_AUTH_DENIED' USING ERRCODE='42501'; END IF;
 IF b->>'version'='persona-applied-delivery-review-v1' AND b->>'operation'='review_applied_delivery_reconciliation' AND b->>'action'='record_applied_delivery_review' AND b->>'finding'='applied_delivery_candidate_hold' AND r IS NULL THEN op:='applied_delivery_reviewer';
 ELSIF b->>'version'='persona-applied-delivery-resolution-approval-v1' AND b->>'operation'='approve_applied_delivery_reconciliation' AND b->>'action'='record_applied_delivery_reconciliation' AND jsonb_typeof(r)='object' AND r->>'version'='persona-applied-delivery-review-v1' AND r->>'operation'='review_applied_delivery_reconciliation' AND r->>'action'='record_applied_delivery_review' AND r->>'finding'='applied_delivery_candidate_hold' AND r->>'review_id'=b->>'review_id' AND r->>'round_id'=b->>'round_id' AND r->>'seal_validation_sha256'=b->>'seal_validation_sha256' AND r->>'actor_binding_id'<>b->>'actor_binding_id' AND r->>'actor_civilization_id'<>b->>'actor_civilization_id' AND r->>'actor_persona_user_id'<>b->>'actor_persona_user_id' AND r->>'authorizing_event_id'<>b->>'authorizing_event_id' THEN op:='applied_delivery_resolution_admin';
 ELSE RAISE EXCEPTION 'R37B_PERSONA_AUTH_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.find_applied_delivery_appointment_v3(uuid,text,uuid,text)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='32a26c43ab78192333a373a1ac525739') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('integration.private_verify_persona_session_v1(jsonb)') AND prosecdef AND md5(prosrc)='375ba4ac3b8b9a4c316602b538b81972') THEN RAISE EXCEPTION 'R37B_PERSONA_AUTH_DRIFT'; END IF;
 PERFORM pg_advisory_xact_lock(124004,21001);
 u:=integration.private_verify_persona_session_v1(c);
 IF u IS NULL OR u IS DISTINCT FROM (b->>'actor_persona_user_id')::uuid THEN RAISE EXCEPTION 'R37B_PERSONA_AUTH_DENIED' USING ERRCODE='42501'; END IF;
 a:=persona_admin.find_applied_delivery_appointment_v3((b->>'actor_binding_id')::uuid,b->>'actor_civilization_id',u,op);
 IF a IS NULL OR a IS DISTINCT FROM (b->>'authorizing_event_id')::uuid THEN RAISE EXCEPTION 'R37B_PERSONA_AUTH_DENIED' USING ERRCODE='42501'; END IF;
 IF op='applied_delivery_resolution_admin' THEN
  ra:=persona_admin.find_applied_delivery_appointment_v3((r->>'actor_binding_id')::uuid,r->>'actor_civilization_id',(r->>'actor_persona_user_id')::uuid,'applied_delivery_reviewer');
  IF ra IS NULL OR ra IS DISTINCT FROM (r->>'authorizing_event_id')::uuid THEN RAISE EXCEPTION 'R37B_REVIEWER_AUTH_DENIED' USING ERRCODE='42501'; END IF;
 END IF;
 RETURN jsonb_build_object('actor_appointment_id',a,'reviewer_appointment_id',ra);
END $f$;
REVOKE ALL ON FUNCTION persona_admin.private_sealed_authority_v1(jsonb,jsonb,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_admin.private_sealed_authority_v1(jsonb,jsonb,jsonb) TO persona_applied_delivery_storage_owner_v1;
DO $g$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='persona_admin.private_sealed_authority_v1(jsonb,jsonb,jsonb)'::regprocedure AND (a.grantee NOT IN(p.proowner,'persona_applied_delivery_storage_owner_v1'::regrole) OR a.grantee<>p.proowner AND a.is_grantable)) THEN RAISE EXCEPTION 'R37B_PERSONA_AUTH_ACL'; END IF;
END $g$;
COMMIT;
