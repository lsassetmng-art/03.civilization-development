-- CivilizationOS: independent operation-specific subject checks, no write authority.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='20s';
DO $g$ DECLARE r text; BEGIN
 IF current_user<>'civilization_auth_owner' OR current_setting('civilization.sealed_authority_install_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) THEN RAISE EXCEPTION 'R37B_CIV_INSTALL_DENIED'; END IF;
 FOREACH r IN ARRAY ARRAY['r37b_civ_sealed_review_v1','r37b_civ_sealed_approval_v1'] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=r AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole(r) OR roleid=to_regrole(r)) THEN RAISE EXCEPTION 'R37B_CIV_ROLE_DENIED'; END IF;
 END LOOP;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.lock_persona_binding_subject_v1(text)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='f19d95779ba047890bae69273d2c6048') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.resolve_persona_binding_v1(text,uuid)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='91eb47edfc349028ab08cffac4610d18') THEN RAISE EXCEPTION 'R37B_CIV_INSTALL_DRIFT'; END IF;
END $g$;
CREATE FUNCTION civilization_auth.sealed_subject_check_v1(p_code text,b jsonb,kind text) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE s record; v uuid;
BEGIN
 IF current_user<>'civilization_auth_owner' OR current_setting('transaction_isolation')<>'read committed' OR jsonb_typeof(b) IS DISTINCT FROM 'object' OR octet_length(b::text)>16384 OR coalesce(b->>'seal_validation_sha256','') !~ '^[0-9a-f]{64}$' OR coalesce(p_code,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37B_CIV_SUBJECT_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT coalesce((kind='review' AND b->>'version'='persona-applied-delivery-review-v1' AND b->>'operation'='review_applied_delivery_reconciliation' AND b->>'action'='record_applied_delivery_review' AND b->>'finding'='applied_delivery_candidate_hold') OR (kind='approval' AND b->>'version'='persona-applied-delivery-resolution-approval-v1' AND b->>'operation'='approve_applied_delivery_reconciliation' AND b->>'action'='record_applied_delivery_reconciliation'),false) THEN RAISE EXCEPTION 'R37B_CIV_SUBJECT_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.lock_persona_binding_subject_v1(text)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='f19d95779ba047890bae69273d2c6048') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.resolve_persona_binding_v1(text,uuid)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='91eb47edfc349028ab08cffac4610d18') THEN RAISE EXCEPTION 'R37B_CIV_SUBJECT_DRIFT'; END IF;
 SELECT * INTO STRICT s FROM civilization_auth.lock_persona_binding_subject_v1(p_code);
 v:=civilization_auth.resolve_persona_binding_v1(p_code,(b->>'actor_persona_user_id')::uuid);
 IF v IS NULL OR v IS DISTINCT FROM (b->>'actor_binding_id')::uuid OR s.cid IS DISTINCT FROM b->>'actor_civilization_id' OR s.sid IS DISTINCT FROM (b->>'actor_civilization_session_id')::uuid THEN RAISE EXCEPTION 'R37B_CIV_SUBJECT_DENIED' USING ERRCODE='42501'; END IF;
 RETURN v;
END $f$;
CREATE FUNCTION civilization_auth.private_sealed_review_subject_v1(p_code text,b jsonb) RETURNS uuid LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ SELECT civilization_auth.sealed_subject_check_v1(p_code,b,'review') $f$;
CREATE FUNCTION civilization_auth.private_sealed_approval_subject_v1(p_code text,b jsonb) RETURNS uuid LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ SELECT civilization_auth.sealed_subject_check_v1(p_code,b,'approval') $f$;
CREATE FUNCTION civilization_auth.private_sealed_reviewer_subject_v1(b jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v uuid;
BEGIN
 IF current_user<>'civilization_auth_owner' OR current_setting('transaction_isolation')<>'read committed' OR jsonb_typeof(b) IS DISTINCT FROM 'object' OR octet_length(b::text)>16384 OR b->>'version' IS DISTINCT FROM 'persona-applied-delivery-review-v1' OR b->>'operation' IS DISTINCT FROM 'review_applied_delivery_reconciliation' OR b->>'action' IS DISTINCT FROM 'record_applied_delivery_review' OR b->>'finding' IS DISTINCT FROM 'applied_delivery_candidate_hold' OR coalesce(b->>'seal_validation_sha256','') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37B_CIV_REVIEWER_DENIED' USING ERRCODE='42501'; END IF;
 SELECT x.binding_id INTO STRICT v FROM civilization_auth.account a JOIN civilization_auth.persona_identity_binding x ON x.account_id=a.account_id WHERE x.binding_id=(b->>'actor_binding_id')::uuid AND x.civilization_id=b->>'actor_civilization_id' AND x.persona_user_id=(b->>'actor_persona_user_id')::uuid AND a.account_status='active' FOR NO KEY UPDATE OF a;
 IF v IS NULL OR EXISTS(SELECT 1 FROM civilization_auth.persona_identity_binding_revocation WHERE binding_id=v) THEN RAISE EXCEPTION 'R37B_CIV_REVIEWER_DENIED' USING ERRCODE='42501'; END IF;
 RETURN v;
END $f$;
REVOKE ALL ON FUNCTION civilization_auth.sealed_subject_check_v1(text,jsonb,text),civilization_auth.private_sealed_review_subject_v1(text,jsonb),civilization_auth.private_sealed_approval_subject_v1(text,jsonb),civilization_auth.private_sealed_reviewer_subject_v1(jsonb) FROM PUBLIC;
GRANT USAGE ON SCHEMA civilization_auth TO r37b_civ_sealed_review_v1,r37b_civ_sealed_approval_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.private_sealed_review_subject_v1(text,jsonb) TO r37b_civ_sealed_review_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.private_sealed_approval_subject_v1(text,jsonb),civilization_auth.private_sealed_reviewer_subject_v1(jsonb) TO r37b_civ_sealed_approval_v1;
DO $g$ DECLARE r text; allowed oid[]; BEGIN
 FOREACH r IN ARRAY ARRAY['r37b_civ_sealed_review_v1','r37b_civ_sealed_approval_v1'] LOOP
  allowed:=CASE WHEN r='r37b_civ_sealed_review_v1' THEN ARRAY['civilization_auth.private_sealed_review_subject_v1(text,jsonb)'::regprocedure::oid] ELSE ARRAY['civilization_auth.private_sealed_approval_subject_v1(text,jsonb)'::regprocedure::oid,'civilization_auth.private_sealed_reviewer_subject_v1(jsonb)'::regprocedure::oid] END;
  IF EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='civilization_auth'::regnamespace AND c.relkind IN ('r','p') AND (has_table_privilege(r,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege(r,c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='civilization_auth'::regnamespace AND NOT (p.oid=ANY(allowed)) AND has_function_privilege(r,p.oid,'EXECUTE')) THEN RAISE EXCEPTION 'R37B_CIV_ACL_DENIED'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN ('civilization_auth.sealed_subject_check_v1(text,jsonb,text)'::regprocedure,'civilization_auth.private_sealed_review_subject_v1(text,jsonb)'::regprocedure,'civilization_auth.private_sealed_approval_subject_v1(text,jsonb)'::regprocedure,'civilization_auth.private_sealed_reviewer_subject_v1(jsonb)'::regprocedure) AND a.grantee<>p.proowner AND (a.is_grantable OR NOT ((a.grantee='r37b_civ_sealed_review_v1'::regrole AND p.oid='civilization_auth.private_sealed_review_subject_v1(text,jsonb)'::regprocedure) OR (a.grantee='r37b_civ_sealed_approval_v1'::regrole AND p.oid IN ('civilization_auth.private_sealed_approval_subject_v1(text,jsonb)'::regprocedure,'civilization_auth.private_sealed_reviewer_subject_v1(jsonb)'::regprocedure))))) THEN RAISE EXCEPTION 'R37B_CIV_ACL_DENIED'; END IF;
END $g$;
COMMIT;
