-- PersonaOS append-only private entry points. Install after R37B storage v2 and persona-sealed-authority.sql.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='20s';
DO $g$ DECLARE r text; BEGIN
 IF current_user<>'persona_applied_delivery_storage_owner_v1' OR current_setting('persona_admin.sealed_write_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=current_user::regrole OR roleid=current_user::regrole) THEN RAISE EXCEPTION 'R37B_WRITE_INSTALL_DENIED'; END IF;
 FOREACH r IN ARRAY ARRAY['r37b_sealed_review_writer_v1','r37b_sealed_approval_writer_v1'] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=r AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole(r) OR roleid=to_regrole(r)) THEN RAISE EXCEPTION 'R37B_WRITE_ROLE_DENIED'; END IF;
 END LOOP;
END $g$;
CREATE FUNCTION persona_applied_delivery_admin.assert_sealed_storage_v1() RETURNS void LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN
 IF current_user<>'persona_applied_delivery_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR (SELECT count(*) FROM pg_class WHERE oid IN ('persona_applied_delivery_admin.applied_delivery_review_v1'::regclass,'persona_applied_delivery_admin.applied_delivery_approval_v1'::regclass) AND relowner=current_user::regrole AND relrowsecurity AND relforcerowsecurity)<>2
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='persona_applied_delivery_admin.decode_signed_body_v1(bytea,text)'::regprocedure AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='6344ab3cc19dede30aa7c24a39127bc8')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='persona_applied_delivery_admin.sealed_observation_link_digest_v2(jsonb)'::regprocedure AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='6a07ab46117cad89c1f1283243fb8005')
 OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid='persona_applied_delivery_admin.applied_delivery_review_v1'::regclass AND t.tgname='prepare_insert' AND t.tgenabled='O' AND p.oid='persona_applied_delivery_admin.prepare_review_row_v2()'::regprocedure AND p.proowner=current_user::regrole AND NOT p.prosecdef AND md5(p.prosrc)='a8f071c053e51e17b660730d261cc3f3')
 OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid='persona_applied_delivery_admin.applied_delivery_approval_v1'::regclass AND t.tgname='prepare_insert' AND t.tgenabled='O' AND p.oid='persona_applied_delivery_admin.prepare_approval_row_v2()'::regprocedure AND p.proowner=current_user::regrole AND NOT p.prosecdef AND md5(p.prosrc)='29b011334a4963475e60b8d29a6c61b225')
 OR (SELECT count(*) FROM pg_trigger WHERE tgrelid IN ('persona_applied_delivery_admin.applied_delivery_review_v1'::regclass,'persona_applied_delivery_admin.applied_delivery_approval_v1'::regclass) AND tgname IN ('immutable_row','immutable_truncate') AND tgenabled='O')<>4
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='persona_admin.private_sealed_authority_v1(jsonb,jsonb,jsonb)'::regprocedure AND proowner='persona_admin_storage_owner_v1'::regrole AND prosecdef AND md5(prosrc)='a212aa9d7f6d077864a923c35951ebcf') THEN RAISE EXCEPTION 'R37B_STORAGE_DRIFT'; END IF;
END $f$;
SELECT persona_applied_delivery_admin.assert_sealed_storage_v1();
CREATE FUNCTION persona_applied_delivery_admin.sealed_review_row_v1(p_id uuid) RETURNS persona_applied_delivery_admin.applied_delivery_review_v1 LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE r persona_applied_delivery_admin.applied_delivery_review_v1%ROWTYPE;
BEGIN
 PERFORM persona_applied_delivery_admin.assert_sealed_storage_v1();
 -- Same transaction-wide appointment lock used by R31. Rows are immutable (no UPDATE/DELETE policy); ordinary SELECT takes AccessShareLock, not row-update rights.
 PERFORM pg_advisory_xact_lock(124004,21001);
 SELECT * INTO STRICT r FROM persona_applied_delivery_admin.applied_delivery_review_v1 WHERE review_id=p_id AND seal_validation_bytes IS NOT NULL AND body->>'seal_validation_sha256' IS NOT NULL AND (body->>'expires_at')::bigint>floor(extract(epoch FROM clock_timestamp())) AND convert_from(source_envelope_bytes,'UTF8')::jsonb->'body'->>'version'='applied-delivery-owner-observation-sealed-v1' AND convert_from(receiver_envelope_bytes,'UTF8')::jsonb->'body'->>'version'='applied-delivery-owner-observation-sealed-v1';
 RETURN r;
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.check_sealed_write_v1(k text,p_bytes bytea,p_claims jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE b jsonb; rb jsonb; r persona_applied_delivery_admin.applied_delivery_review_v1%ROWTYPE;
BEGIN
 PERFORM persona_applied_delivery_admin.assert_sealed_storage_v1();
 b:=persona_applied_delivery_admin.decode_signed_body_v1(p_bytes,k);
 IF coalesce(b->>'seal_validation_sha256','') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37B_WRITE_DENIED' USING ERRCODE='42501'; END IF;
 IF k='approval' THEN
  r:=persona_applied_delivery_admin.sealed_review_row_v1((b->>'review_id')::uuid); rb:=r.body;
  IF encode(r.review_receipt_sha256,'hex') IS DISTINCT FROM b->>'review_receipt_sha256' OR rb->>'deployment' IS DISTINCT FROM b->>'deployment' OR rb->>'round_id' IS DISTINCT FROM b->>'round_id' OR persona_applied_delivery_admin.evidence_body_v1(rb) IS DISTINCT FROM persona_applied_delivery_admin.evidence_body_v1(b) OR (b->>'issued_at')::bigint<(rb->>'issued_at')::bigint OR (b->>'expires_at')::bigint>(rb->>'expires_at')::bigint THEN RAISE EXCEPTION 'R37B_APPROVAL_REVIEW_DENIED' USING ERRCODE='42501'; END IF;
 END IF;
 RETURN persona_admin.private_sealed_authority_v1(b,p_claims,rb);
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.private_load_sealed_review_v1(p_id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r persona_applied_delivery_admin.applied_delivery_review_v1%ROWTYPE;
BEGIN
 r:=persona_applied_delivery_admin.sealed_review_row_v1(p_id);
 RETURN jsonb_build_object('review_id',r.review_id,'canonical_bytes_hex',encode(r.canonical_bytes,'hex'),'signature_hex',encode(r.signature_bytes,'hex'),'source_envelope_hex',encode(r.source_envelope_bytes,'hex'),'receiver_envelope_hex',encode(r.receiver_envelope_bytes,'hex'),'seal_validation_hex',encode(r.seal_validation_bytes,'hex'),'signed_sha256',encode(r.signed_sha256,'hex'),'review_receipt_sha256',encode(r.review_receipt_sha256,'hex'));
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.private_check_sealed_review_v1(p_bytes bytea,p_claims jsonb) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ SELECT persona_applied_delivery_admin.check_sealed_write_v1('review',p_bytes,p_claims) $f$;
CREATE FUNCTION persona_applied_delivery_admin.private_check_sealed_approval_v1(p_bytes bytea,p_claims jsonb) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ SELECT persona_applied_delivery_admin.check_sealed_write_v1('approval',p_bytes,p_claims) $f$;
CREATE FUNCTION persona_applied_delivery_admin.private_record_sealed_review_v1(p_bytes bytea,p_sig bytea,p_source bytea,p_receiver bytea,p_seal bytea,p_claims jsonb) RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE b jsonb; a jsonb; d bytea;
BEGIN
 a:=persona_applied_delivery_admin.check_sealed_write_v1('review',p_bytes,p_claims);
 b:=persona_applied_delivery_admin.decode_signed_body_v1(p_bytes,'review');
 INSERT INTO persona_applied_delivery_admin.applied_delivery_review_v1(review_id,round_id,canonical_bytes,signature_bytes,source_envelope_bytes,receiver_envelope_bytes,seal_validation_bytes) VALUES((b->>'review_id')::uuid,(b->>'round_id')::uuid,p_bytes,p_sig,p_source,p_receiver,p_seal) RETURNING review_receipt_sha256 INTO d;
 IF persona_applied_delivery_admin.check_sealed_write_v1('review',p_bytes,p_claims) IS DISTINCT FROM a THEN RAISE EXCEPTION 'R37B_RECHECK_DENIED'; END IF;
 RETURN encode(d,'hex');
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.private_record_sealed_approval_v1(p_bytes bytea,p_sig bytea,p_claims jsonb) RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE b jsonb; a jsonb; d bytea;
BEGIN
 a:=persona_applied_delivery_admin.check_sealed_write_v1('approval',p_bytes,p_claims);
 b:=persona_applied_delivery_admin.decode_signed_body_v1(p_bytes,'approval');
 INSERT INTO persona_applied_delivery_admin.applied_delivery_approval_v1(approval_id,decision_id,review_id,review_receipt_sha256,canonical_bytes,signature_bytes) VALUES((b->>'approval_id')::uuid,(b->>'decision_id')::uuid,(b->>'review_id')::uuid,decode(b->>'review_receipt_sha256','hex'),p_bytes,p_sig) RETURNING signed_sha256 INTO d;
 IF persona_applied_delivery_admin.check_sealed_write_v1('approval',p_bytes,p_claims) IS DISTINCT FROM a THEN RAISE EXCEPTION 'R37B_RECHECK_DENIED'; END IF;
 RETURN encode(d,'hex');
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.private_recheck_sealed_review_v1(p_bytes bytea,p_sig bytea,p_source bytea,p_receiver bytea,p_seal bytea,p_digest text,p_claims jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE b jsonb; a jsonb;
BEGIN
 a:=persona_applied_delivery_admin.check_sealed_write_v1('review',p_bytes,p_claims); b:=persona_applied_delivery_admin.decode_signed_body_v1(p_bytes,'review');
 IF coalesce(p_digest,'') !~ '^[0-9a-f]{64}$' OR NOT EXISTS(SELECT 1 FROM persona_applied_delivery_admin.applied_delivery_review_v1 r WHERE r.review_id=(b->>'review_id')::uuid AND r.body=b AND r.canonical_bytes=p_bytes AND r.signature_bytes=p_sig AND r.source_envelope_bytes=p_source AND r.receiver_envelope_bytes=p_receiver AND r.seal_validation_bytes=p_seal AND r.review_receipt_sha256=decode(p_digest,'hex')) THEN RAISE EXCEPTION 'R37B_RECHECK_DENIED' USING ERRCODE='42501'; END IF;
 RETURN a||jsonb_build_object('record_digest',p_digest);
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.private_recheck_sealed_approval_v1(p_bytes bytea,p_sig bytea,p_digest text,p_claims jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE b jsonb; a jsonb;
BEGIN
 a:=persona_applied_delivery_admin.check_sealed_write_v1('approval',p_bytes,p_claims); b:=persona_applied_delivery_admin.decode_signed_body_v1(p_bytes,'approval');
 IF coalesce(p_digest,'') !~ '^[0-9a-f]{64}$' OR NOT EXISTS(SELECT 1 FROM persona_applied_delivery_admin.applied_delivery_approval_v1 r WHERE r.approval_id=(b->>'approval_id')::uuid AND r.body=b AND r.canonical_bytes=p_bytes AND r.signature_bytes=p_sig AND r.signed_sha256=decode(p_digest,'hex')) THEN RAISE EXCEPTION 'R37B_RECHECK_DENIED' USING ERRCODE='42501'; END IF;
 RETURN a||jsonb_build_object('record_digest',p_digest);
END $f$;
REVOKE ALL ON FUNCTION persona_applied_delivery_admin.assert_sealed_storage_v1(),persona_applied_delivery_admin.sealed_review_row_v1(uuid),persona_applied_delivery_admin.check_sealed_write_v1(text,bytea,jsonb),persona_applied_delivery_admin.private_check_sealed_review_v1(bytea,jsonb),persona_applied_delivery_admin.private_record_sealed_review_v1(bytea,bytea,bytea,bytea,bytea,jsonb),persona_applied_delivery_admin.private_recheck_sealed_review_v1(bytea,bytea,bytea,bytea,bytea,text,jsonb),persona_applied_delivery_admin.private_load_sealed_review_v1(uuid),persona_applied_delivery_admin.private_check_sealed_approval_v1(bytea,jsonb),persona_applied_delivery_admin.private_record_sealed_approval_v1(bytea,bytea,jsonb),persona_applied_delivery_admin.private_recheck_sealed_approval_v1(bytea,bytea,text,jsonb) FROM PUBLIC;
GRANT USAGE ON SCHEMA persona_applied_delivery_admin TO r37b_sealed_review_writer_v1,r37b_sealed_approval_writer_v1;
GRANT EXECUTE ON FUNCTION persona_applied_delivery_admin.private_check_sealed_review_v1(bytea,jsonb),persona_applied_delivery_admin.private_record_sealed_review_v1(bytea,bytea,bytea,bytea,bytea,jsonb),persona_applied_delivery_admin.private_recheck_sealed_review_v1(bytea,bytea,bytea,bytea,bytea,text,jsonb) TO r37b_sealed_review_writer_v1;
GRANT EXECUTE ON FUNCTION persona_applied_delivery_admin.private_load_sealed_review_v1(uuid),persona_applied_delivery_admin.private_check_sealed_approval_v1(bytea,jsonb),persona_applied_delivery_admin.private_record_sealed_approval_v1(bytea,bytea,jsonb),persona_applied_delivery_admin.private_recheck_sealed_approval_v1(bytea,bytea,text,jsonb) TO r37b_sealed_approval_writer_v1;
DO $g$ DECLARE r text; allowed oid[]; BEGIN
 FOREACH r IN ARRAY ARRAY['r37b_sealed_review_writer_v1','r37b_sealed_approval_writer_v1'] LOOP
  allowed:=CASE WHEN r='r37b_sealed_review_writer_v1' THEN ARRAY['persona_applied_delivery_admin.private_check_sealed_review_v1(bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_record_sealed_review_v1(bytea,bytea,bytea,bytea,bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_recheck_sealed_review_v1(bytea,bytea,bytea,bytea,bytea,text,jsonb)'::regprocedure::oid] ELSE ARRAY['persona_applied_delivery_admin.private_load_sealed_review_v1(uuid)'::regprocedure::oid,'persona_applied_delivery_admin.private_check_sealed_approval_v1(bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_record_sealed_approval_v1(bytea,bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_recheck_sealed_approval_v1(bytea,bytea,text,jsonb)'::regprocedure::oid] END;
  IF EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('persona_applied_delivery_admin','persona_admin','personaos','auth','integration','civilization') AND c.relkind IN ('r','p') AND (has_table_privilege(r,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege(r,c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) OR EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname IN ('persona_applied_delivery_admin','persona_admin','personaos','auth','integration','civilization') AND NOT (p.oid=ANY(allowed)) AND has_schema_privilege(r,n.oid,'USAGE') AND has_function_privilege(r,p.oid,'EXECUTE')) THEN RAISE EXCEPTION 'R37B_WRITE_ACL_DENIED'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN ('persona_applied_delivery_admin.assert_sealed_storage_v1()'::regprocedure::oid,'persona_applied_delivery_admin.sealed_review_row_v1(uuid)'::regprocedure::oid,'persona_applied_delivery_admin.check_sealed_write_v1(text,bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_check_sealed_review_v1(bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_record_sealed_review_v1(bytea,bytea,bytea,bytea,bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_recheck_sealed_review_v1(bytea,bytea,bytea,bytea,bytea,text,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_load_sealed_review_v1(uuid)'::regprocedure::oid,'persona_applied_delivery_admin.private_check_sealed_approval_v1(bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_record_sealed_approval_v1(bytea,bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_recheck_sealed_approval_v1(bytea,bytea,text,jsonb)'::regprocedure::oid) AND a.grantee<>p.proowner AND (a.is_grantable OR NOT ((a.grantee='r37b_sealed_review_writer_v1'::regrole AND p.oid IN ('persona_applied_delivery_admin.private_check_sealed_review_v1(bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_record_sealed_review_v1(bytea,bytea,bytea,bytea,bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_recheck_sealed_review_v1(bytea,bytea,bytea,bytea,bytea,text,jsonb)'::regprocedure::oid)) OR (a.grantee='r37b_sealed_approval_writer_v1'::regrole AND p.oid IN ('persona_applied_delivery_admin.private_load_sealed_review_v1(uuid)'::regprocedure::oid,'persona_applied_delivery_admin.private_check_sealed_approval_v1(bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_record_sealed_approval_v1(bytea,bytea,jsonb)'::regprocedure::oid,'persona_applied_delivery_admin.private_recheck_sealed_approval_v1(bytea,bytea,text,jsonb)'::regprocedure::oid))))) THEN RAISE EXCEPTION 'R37B_WRITE_ACL_DENIED'; END IF;
END $g$;
COMMIT;
