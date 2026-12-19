-- R37B storage migration: owner-only, no live service, grant, consume, or execution permission.
-- Derived from exact R35 SQL SHA256 99996d928e679602c4859a7894c3fbe12e47aeb98d6af39f52737fbfad44cd5c.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $g$ BEGIN
 IF current_user<>'persona_applied_delivery_storage_owner_v1' OR current_setting('persona_admin.applied_delivery_sealed_storage_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R37B_INSTALL_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=current_user::regrole OR roleid=current_user::regrole) THEN RAISE EXCEPTION 'R37B_OWNER_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_namespace WHERE nspname='persona_applied_delivery_admin' AND nspowner=current_user::regrole) THEN RAISE EXCEPTION 'R37B_SCHEMA_OWNER_DENIED'; END IF;
END $g$;
LOCK TABLE persona_applied_delivery_admin.applied_delivery_review_v1,persona_applied_delivery_admin.applied_delivery_approval_v1 IN ACCESS EXCLUSIVE MODE;
DO $g$ DECLARE t text; f text; oid0 oid; owner0 oid:=current_user::regrole; BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_applied_delivery_admin.prepare_review_row_v1()') AND proowner=owner0 AND NOT prosecdef AND proconfig=ARRAY['search_path=pg_catalog'] AND encode(sha256(convert_to(prosrc,'UTF8')),'hex')='93dc677a154b30fa21d40acf5a1a16cf91ddeddc6e076fa76c43db255b134cb8') THEN RAISE EXCEPTION 'R37B_R35_FUNCTION_DRIFT:prepare_review_row_v1'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_applied_delivery_admin.prepare_approval_row_v1()') AND proowner=owner0 AND NOT prosecdef AND proconfig=ARRAY['search_path=pg_catalog'] AND encode(sha256(convert_to(prosrc,'UTF8')),'hex')='bb4a235ef0030a1661616da6dd6337c34de58edfe7167342fd29d18a02497c7a') THEN RAISE EXCEPTION 'R37B_R35_FUNCTION_DRIFT:prepare_approval_row_v1'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_applied_delivery_admin.decode_signed_body_v1(bytea,text)') AND proowner=owner0 AND NOT prosecdef AND proconfig=ARRAY['search_path=pg_catalog'] AND encode(sha256(convert_to(prosrc,'UTF8')),'hex')='81d85224003c249d8b7be09c4a7af2b3a77cf25a3fa14860293e3d0494052b10') THEN RAISE EXCEPTION 'R37B_R35_FUNCTION_DRIFT:decode_signed_body_v1'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_applied_delivery_admin.evidence_body_v1(jsonb)') AND proowner=owner0 AND NOT prosecdef AND proconfig=ARRAY['search_path=pg_catalog'] AND encode(sha256(convert_to(prosrc,'UTF8')),'hex')='36c028a9b95155cc0a406b90024b07b962f1a343bf6cb5ced9392445bf9dc6a4') THEN RAISE EXCEPTION 'R37B_R35_FUNCTION_DRIFT:evidence_body_v1'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_applied_delivery_admin.reject_mutation_v1()') AND proowner=owner0 AND NOT prosecdef AND proconfig=ARRAY['search_path=pg_catalog'] AND encode(sha256(convert_to(prosrc,'UTF8')),'hex')='937d0e0383723d60230f0bed80f66172289c864000db953fd12a658cb9dddde3') THEN RAISE EXCEPTION 'R37B_R35_FUNCTION_DRIFT:reject_mutation_v1'; END IF;
 FOREACH t IN ARRAY ARRAY['applied_delivery_review_v1','applied_delivery_approval_v1'] LOOP
  oid0:=to_regclass('persona_applied_delivery_admin.'||t);
  IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid=oid0 AND relowner=owner0 AND relkind='r' AND relrowsecurity AND relforcerowsecurity) OR EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid=oid0 AND a.grantee<>owner0) OR EXISTS(SELECT 1 FROM pg_attribute a CROSS JOIN LATERAL aclexplode(a.attacl) x WHERE a.attrelid=oid0 AND x.grantee<>owner0) THEN RAISE EXCEPTION 'R37B_TABLE_ACL_DRIFT'; END IF;
  f:=CASE WHEN t='applied_delivery_review_v1' THEN 'prepare_review_row_v1' ELSE 'prepare_approval_row_v1' END;
  IF (SELECT count(*) FROM pg_trigger WHERE tgrelid=oid0 AND NOT tgisinternal)<>3 OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid=oid0 AND tgname='prepare_insert' AND tgenabled='O' AND tgtype=7 AND tgfoid=to_regprocedure('persona_applied_delivery_admin.'||f||'()') AND tgqual IS NULL AND tgnargs=0) OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid=oid0 AND tgname='immutable_row' AND tgenabled='O' AND tgtype=27 AND tgfoid='persona_applied_delivery_admin.reject_mutation_v1()'::regprocedure AND tgqual IS NULL AND tgnargs=0) OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid=oid0 AND tgname='immutable_truncate' AND tgenabled='O' AND tgtype=34 AND tgfoid='persona_applied_delivery_admin.reject_mutation_v1()'::regprocedure AND tgqual IS NULL AND tgnargs=0) THEN RAISE EXCEPTION 'R37B_TRIGGER_DRIFT'; END IF;
  IF (SELECT count(*) FROM pg_policy WHERE polrelid=oid0)<>2 OR NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid=oid0 AND polname='owner_read' AND polcmd='r' AND polpermissive AND polroles=ARRAY[owner0] AND pg_get_expr(polqual,polrelid)='true' AND polwithcheck IS NULL) OR NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid=oid0 AND polname='owner_insert' AND polcmd='a' AND polpermissive AND polroles=ARRAY[owner0] AND polqual IS NULL AND pg_get_expr(polwithcheck,polrelid)='true') THEN RAISE EXCEPTION 'R37B_POLICY_DRIFT'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN ('persona_applied_delivery_admin.prepare_review_row_v1()'::regprocedure,'persona_applied_delivery_admin.prepare_approval_row_v1()'::regprocedure,'persona_applied_delivery_admin.decode_signed_body_v1(bytea,text)'::regprocedure,'persona_applied_delivery_admin.evidence_body_v1(jsonb)'::regprocedure,'persona_applied_delivery_admin.reject_mutation_v1()'::regprocedure) AND a.grantee<>owner0) THEN RAISE EXCEPTION 'R37B_FUNCTION_ACL_DRIFT'; END IF;
 -- No v1 sealed rows may be promoted or reinterpreted. A legacy approval is an explicit migration blocker.
 IF EXISTS(SELECT 1 FROM persona_applied_delivery_admin.applied_delivery_review_v1 WHERE body->'seal_validation_sha256' IS DISTINCT FROM 'null'::jsonb OR seal_validation_bytes IS NOT NULL OR convert_from(source_envelope_bytes,'UTF8')::jsonb->'body'->>'version' IS DISTINCT FROM 'applied-delivery-owner-observation-v1' OR convert_from(receiver_envelope_bytes,'UTF8')::jsonb->'body'->>'version' IS DISTINCT FROM 'applied-delivery-owner-observation-v1') OR EXISTS(SELECT 1 FROM persona_applied_delivery_admin.applied_delivery_approval_v1) THEN RAISE EXCEPTION 'R37B_LEGACY_SEALED_HISTORY_HOLD'; END IF;
END $g$;
CREATE FUNCTION persona_applied_delivery_admin.sealed_observation_link_digest_v2(e jsonb) RETURNS text LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE k text[]:=ARRAY['version','deployment','side','key_sha256','round_id','world','event_id','wire_sha256','observation_sha256','original_sha256','source_signed_sha256','seal_sha256','observation_bytes_base64','original_bytes_base64','seal_bytes_base64','issued_at','expires_at']; b jsonb:=e->'body'; x text; wire text; sig bytea;
BEGIN
 IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(b))<>cardinality(k) OR NOT (b ?& k) THEN RAISE EXCEPTION 'R37B_SEALED_LINK_DENIED'; END IF;
 FOREACH x IN ARRAY k LOOP
  IF x IN ('issued_at','expires_at') THEN
   IF jsonb_typeof(b->x) IS DISTINCT FROM 'number' OR coalesce(b->>x,'') !~ '^[1-9][0-9]{0,11}$' THEN RAISE EXCEPTION 'R37B_SEALED_LINK_DENIED'; END IF;
  ELSIF x IN ('original_sha256','source_signed_sha256','original_bytes_base64','seal_bytes_base64') AND b->x='null'::jsonb THEN NULL;
  ELSIF jsonb_typeof(b->x) IS DISTINCT FROM 'string' OR (b->>x) !~ '^[A-Za-z0-9._:+/=-]+$' OR octet_length(b->>x)>131072 THEN RAISE EXCEPTION 'R37B_SEALED_LINK_DENIED'; END IF;
 END LOOP;
 IF b->>'version' IS DISTINCT FROM 'applied-delivery-owner-observation-sealed-v1' OR coalesce(b->>'key_sha256','') !~ '^[0-9a-f]{64}$' OR coalesce(b->>'seal_sha256','') !~ '^[0-9a-f]{64}$' OR coalesce(e->>'signature','') !~ '^[A-Za-z0-9_-]{86}$' THEN RAISE EXCEPTION 'R37B_SEALED_LINK_DENIED'; END IF;
 sig:=decode(translate(e->>'signature','-_','+/')||'==','base64');
 IF octet_length(sig)<>64 OR rtrim(translate(replace(encode(sig,'base64'),E'\n',''),'+/','-_'),'=') IS DISTINCT FROM e->>'signature' THEN RAISE EXCEPTION 'R37B_SEALED_LINK_DENIED'; END IF;
 SELECT '['||string_agg((b->j.key)::text,',' ORDER BY j.ord)||']' INTO wire FROM unnest(k) WITH ORDINALITY j(key,ord);
 RETURN encode(sha256(convert_to('applied-delivery-owner-observation-sealed-v1','UTF8')||decode('00','hex')||convert_to(wire,'UTF8')||sig),'hex');
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.prepare_review_row_v2() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE b jsonb; s jsonb; r jsonb; side jsonb; key text; epoch bigint; wanted_version text; sb jsonb; rb jsonb; seal jsonb; source_digest text;
BEGIN
 IF current_user<>'persona_applied_delivery_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R35_STORAGE_WRITE_DENIED' USING ERRCODE='42501'; END IF;
 b:=persona_applied_delivery_admin.decode_signed_body_v1(NEW.canonical_bytes,'review');
 IF NEW.review_id IS DISTINCT FROM (b->>'review_id')::uuid OR NEW.round_id IS DISTINCT FROM (b->>'round_id')::uuid OR NEW.body IS NOT NULL OR NEW.signed_sha256 IS NOT NULL OR NEW.evidence_sha256 IS NOT NULL OR NEW.review_receipt_sha256 IS NOT NULL OR NEW.recorded_at IS NOT NULL THEN RAISE EXCEPTION 'R35_DERIVED_FIELDS_DENIED'; END IF;
 epoch:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF epoch<(b->>'issued_at')::bigint OR epoch>=(b->>'expires_at')::bigint THEN RAISE EXCEPTION 'R35_EXPIRED'; END IF;
 IF (b->>'seal_validation_sha256' IS NULL AND NEW.seal_validation_bytes IS NOT NULL) OR (b->>'seal_validation_sha256' IS NOT NULL AND (NEW.seal_validation_bytes IS NULL OR encode(sha256(NEW.seal_validation_bytes),'hex')<>b->>'seal_validation_sha256')) THEN RAISE EXCEPTION 'R35_SEAL_BYTES_DENIED'; END IF;
 s:=convert_from(NEW.source_envelope_bytes,'UTF8')::jsonb; r:=convert_from(NEW.receiver_envelope_bytes,'UTF8')::jsonb;
 wanted_version:=CASE WHEN b->>'seal_validation_sha256' IS NULL THEN 'applied-delivery-owner-observation-v1' ELSE 'applied-delivery-owner-observation-sealed-v1' END;
 FOREACH side IN ARRAY ARRAY[s,r] LOOP
  IF jsonb_typeof(side) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(side))<>2 OR NOT (side ?& ARRAY['body','signature']) OR jsonb_typeof(side->'body') IS DISTINCT FROM 'object' OR coalesce(side->>'signature','') !~ '^[A-Za-z0-9_-]{86}$' OR side->'body'->>'version' IS DISTINCT FROM wanted_version OR coalesce(side->'body'->>'expires_at','') !~ '^[0-9]{1,12}$' OR (side->'body'->>'expires_at')::bigint<(b->>'expires_at')::bigint THEN RAISE EXCEPTION 'R35_OBSERVATION_LINK_DENIED'; END IF;
  FOREACH key IN ARRAY ARRAY['deployment','round_id','world','event_id','wire_sha256'] LOOP
   IF side->'body'->>key IS DISTINCT FROM b->>key THEN RAISE EXCEPTION 'R35_OBSERVATION_LINK_DENIED'; END IF;
  END LOOP;
 END LOOP;
 IF s->'body'->>'side' IS DISTINCT FROM 'source' OR r->'body'->>'side' IS DISTINCT FROM 'receiver' OR s->'body'->>'observation_sha256' IS DISTINCT FROM b->>'source_observation_sha256' OR r->'body'->>'observation_sha256' IS DISTINCT FROM b->>'receiver_observation_sha256' OR s->'body'->>'original_sha256' IS DISTINCT FROM b->>'original_signature_observation_sha256' OR encode(sha256(decode(s->'body'->>'observation_bytes_base64','base64')),'hex') IS DISTINCT FROM b->>'source_observation_sha256' OR encode(sha256(decode(r->'body'->>'observation_bytes_base64','base64')),'hex') IS DISTINCT FROM b->>'receiver_observation_sha256' OR encode(sha256(decode(s->'body'->>'original_bytes_base64','base64')),'hex') IS DISTINCT FROM b->>'original_signature_observation_sha256' THEN RAISE EXCEPTION 'R35_OBSERVATION_LINK_DENIED'; END IF;
 IF wanted_version='applied-delivery-owner-observation-sealed-v1' THEN
  sb:=s->'body'; rb:=r->'body';
  source_digest:=persona_applied_delivery_admin.sealed_observation_link_digest_v2(s);
  PERFORM persona_applied_delivery_admin.sealed_observation_link_digest_v2(r);
  IF sb->>'seal_sha256' IS DISTINCT FROM b->>'seal_validation_sha256' OR rb->>'seal_sha256' IS DISTINCT FROM b->>'seal_validation_sha256' OR sb->'source_signed_sha256' IS DISTINCT FROM 'null'::jsonb OR rb->>'source_signed_sha256' IS DISTINCT FROM source_digest OR rb->'original_sha256' IS DISTINCT FROM 'null'::jsonb OR rb->'original_bytes_base64' IS DISTINCT FROM 'null'::jsonb OR rb->'seal_bytes_base64' IS DISTINCT FROM 'null'::jsonb OR sb->>'key_sha256'=rb->>'key_sha256' OR decode(sb->>'seal_bytes_base64','base64') IS DISTINCT FROM NEW.seal_validation_bytes OR (sb->>'issued_at')::bigint>epoch OR (rb->>'issued_at')::bigint>epoch OR (sb->>'expires_at')::bigint-(sb->>'issued_at')::bigint NOT BETWEEN 1 AND 120 OR (rb->>'expires_at')::bigint-(rb->>'issued_at')::bigint NOT BETWEEN 1 AND 120 OR (rb->>'issued_at')::bigint<(sb->>'issued_at')::bigint OR (rb->>'expires_at')::bigint>(sb->>'expires_at')::bigint THEN RAISE EXCEPTION 'R37B_SEALED_LINK_DENIED'; END IF;
  seal:=convert_from(NEW.seal_validation_bytes,'UTF8')::jsonb;
  IF jsonb_typeof(seal) IS DISTINCT FROM 'object' OR seal->>'contract' IS DISTINCT FROM 'civilization-applied-delivery-producer-seal-observation-v1' OR seal->'seal_verified' IS DISTINCT FROM 'true'::jsonb OR seal->'terminal' IS DISTINCT FROM 'false'::jsonb OR seal->'clearance' IS DISTINCT FROM 'false'::jsonb OR seal->'dispatch_resume' IS DISTINCT FROM 'false'::jsonb OR seal->'day_close' IS DISTINCT FROM 'false'::jsonb OR seal->>'world' IS DISTINCT FROM b->>'world' OR seal->>'event_id' IS DISTINCT FROM b->>'event_id' OR seal->>'wire_sha256' IS DISTINCT FROM b->>'wire_sha256' OR seal->>'utc_day' IS DISTINCT FROM b->>'utc_day' OR seal->'source_position' IS DISTINCT FROM b->'source_position' OR seal->>'original_signature_observation_sha256' IS DISTINCT FROM b->>'original_signature_observation_sha256' THEN RAISE EXCEPTION 'R37B_SEALED_LINK_DENIED'; END IF;
 END IF;
 NEW.body:=b;
 NEW.signed_sha256:=sha256(convert_to(b->>'version','UTF8')||decode('00','hex')||NEW.canonical_bytes||NEW.signature_bytes);
 NEW.evidence_sha256:=sha256(convert_to(persona_applied_delivery_admin.evidence_body_v1(b)::text,'UTF8'));
 NEW.review_receipt_sha256:=sha256(convert_to('persona-applied-delivery-review-receipt-v1','UTF8')||decode('00','hex')||NEW.signed_sha256||sha256(NEW.source_envelope_bytes)||sha256(NEW.receiver_envelope_bytes));
 NEW.recorded_at:=clock_timestamp(); RETURN NEW;
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.prepare_approval_row_v2() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE b jsonb; r persona_applied_delivery_admin.applied_delivery_review_v1%ROWTYPE; epoch bigint;
BEGIN
 IF current_user<>'persona_applied_delivery_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R35_STORAGE_WRITE_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO r FROM persona_applied_delivery_admin.applied_delivery_review_v1 WHERE review_id=NEW.review_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'R35_REVIEW_REQUIRED'; END IF;
 IF r.body->>'seal_validation_sha256' IS NULL OR r.seal_validation_bytes IS NULL THEN RAISE EXCEPTION 'R35_UNSEALED_APPROVAL_DENIED'; END IF;
 IF convert_from(r.source_envelope_bytes,'UTF8')::jsonb->'body'->>'version' IS DISTINCT FROM 'applied-delivery-owner-observation-sealed-v1' OR convert_from(r.receiver_envelope_bytes,'UTF8')::jsonb->'body'->>'version' IS DISTINCT FROM 'applied-delivery-owner-observation-sealed-v1' THEN RAISE EXCEPTION 'R37B_APPROVAL_SEALED_VERSION_REQUIRED'; END IF;
 b:=persona_applied_delivery_admin.decode_signed_body_v1(NEW.canonical_bytes,'approval');
 IF NEW.approval_id IS DISTINCT FROM (b->>'approval_id')::uuid OR NEW.decision_id IS DISTINCT FROM (b->>'decision_id')::uuid OR NEW.review_id IS DISTINCT FROM (b->>'review_id')::uuid OR NEW.review_receipt_sha256 IS DISTINCT FROM r.review_receipt_sha256 OR encode(NEW.review_receipt_sha256,'hex') IS DISTINCT FROM b->>'review_receipt_sha256' OR NEW.body IS NOT NULL OR NEW.signed_sha256 IS NOT NULL OR NEW.evidence_sha256 IS NOT NULL OR NEW.recorded_at IS NOT NULL THEN RAISE EXCEPTION 'R35_APPROVAL_LINK_DENIED'; END IF;
 epoch:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF epoch<(b->>'issued_at')::bigint OR epoch>=(b->>'expires_at')::bigint OR (b->>'issued_at')::bigint<(r.body->>'issued_at')::bigint OR (b->>'expires_at')::bigint>(r.body->>'expires_at')::bigint OR b->>'deployment' IS DISTINCT FROM r.body->>'deployment' OR b->>'round_id' IS DISTINCT FROM r.body->>'round_id' OR persona_applied_delivery_admin.evidence_body_v1(b) IS DISTINCT FROM persona_applied_delivery_admin.evidence_body_v1(r.body) OR b->>'actor_binding_id'=r.body->>'actor_binding_id' OR b->>'actor_civilization_id'=r.body->>'actor_civilization_id' OR b->>'actor_persona_user_id'=r.body->>'actor_persona_user_id' OR b->>'authorizing_event_id'=r.body->>'authorizing_event_id' OR b->>'signing_key_sha256'=r.body->>'signing_key_sha256' THEN RAISE EXCEPTION 'R35_APPROVAL_LINK_DENIED'; END IF;
 NEW.body:=b; NEW.signed_sha256:=sha256(convert_to(b->>'version','UTF8')||decode('00','hex')||NEW.canonical_bytes||NEW.signature_bytes); NEW.evidence_sha256:=r.evidence_sha256; NEW.recorded_at:=clock_timestamp(); RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION persona_applied_delivery_admin.sealed_observation_link_digest_v2(jsonb),persona_applied_delivery_admin.prepare_review_row_v2(),persona_applied_delivery_admin.prepare_approval_row_v2() FROM PUBLIC;
CREATE OR REPLACE TRIGGER prepare_insert BEFORE INSERT ON persona_applied_delivery_admin.applied_delivery_review_v1 FOR EACH ROW EXECUTE FUNCTION persona_applied_delivery_admin.prepare_review_row_v2();
CREATE OR REPLACE TRIGGER prepare_insert BEFORE INSERT ON persona_applied_delivery_admin.applied_delivery_approval_v1 FOR EACH ROW EXECUTE FUNCTION persona_applied_delivery_admin.prepare_approval_row_v2();
DO $g$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN ('persona_applied_delivery_admin.sealed_observation_link_digest_v2(jsonb)'::regprocedure,'persona_applied_delivery_admin.prepare_review_row_v2()'::regprocedure,'persona_applied_delivery_admin.prepare_approval_row_v2()'::regprocedure) AND (p.proowner<>current_user::regrole OR p.prosecdef OR a.grantee<>p.proowner)) THEN RAISE EXCEPTION 'R37B_NEW_ACL_DENIED'; END IF;
END $g$;
COMMIT;
