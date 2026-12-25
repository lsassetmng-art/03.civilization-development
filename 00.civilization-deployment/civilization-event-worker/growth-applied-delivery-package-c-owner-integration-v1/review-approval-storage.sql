-- R35 R30-approved append-only review/approval storage. No application EXECUTE or write grants.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $g$ BEGIN
 IF current_user<>'persona_applied_delivery_storage_owner_v1' OR current_setting('persona_admin.applied_delivery_storage_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R35_INSTALL_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=current_user::regrole OR roleid=current_user::regrole) OR NOT EXISTS(SELECT 1 FROM pg_namespace WHERE nspname='persona_applied_delivery_admin' AND nspowner=current_user::regrole AND NOT EXISTS(SELECT 1 FROM aclexplode(coalesce(nspacl,acldefault('n',nspowner))) a WHERE a.grantee<>nspowner)) THEN RAISE EXCEPTION 'R35_OWNER_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname='persona_applied_delivery_admin') OR EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace WHERE n.nspname='persona_applied_delivery_admin') THEN RAISE EXCEPTION 'R35_EXISTING_STORAGE_DENIED'; END IF;
END $g$;
CREATE FUNCTION persona_applied_delivery_admin.decode_signed_body_v1(p_bytes bytea,p_kind text) RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE k text[]; uuid_keys text[]; v jsonb; b jsonb; i int; x text;
BEGIN
 IF p_bytes IS NULL OR octet_length(p_bytes) NOT BETWEEN 1 AND 16384 OR p_kind IS NULL OR p_kind NOT IN ('review','approval') THEN RAISE EXCEPTION 'R35_BODY_DENIED'; END IF;
 k:=CASE WHEN p_kind='review' THEN ARRAY['version','deployment','operation','signing_key_sha256','review_id','round_id','world','event_id','wire_sha256','utc_day','source_position','source_observation_sha256','receiver_observation_sha256','original_signature_observation_sha256','journal_sha256','outbox_sha256','receipts_sha256','reservations_sha256','reviewed_receipt_sha256','receiver_event_sha256','receiver_commit_sha256','receiver_authority_sha256','receiver_acceptance_sha256','policy_sha256','target_sha256','seal_validation_sha256','actor_binding_id','actor_civilization_id','actor_persona_user_id','actor_civilization_session_id','actor_persona_session_id','authorizing_event_id','finding','action','issued_at','expires_at']::text[] ELSE ARRAY['version','deployment','operation','signing_key_sha256','review_id','approval_id','decision_id','round_id','world','event_id','wire_sha256','utc_day','source_position','source_observation_sha256','receiver_observation_sha256','original_signature_observation_sha256','journal_sha256','outbox_sha256','receipts_sha256','reservations_sha256','reviewed_receipt_sha256','receiver_event_sha256','receiver_commit_sha256','receiver_authority_sha256','receiver_acceptance_sha256','policy_sha256','target_sha256','seal_validation_sha256','review_receipt_sha256','actor_binding_id','actor_civilization_id','actor_persona_user_id','actor_civilization_session_id','actor_persona_session_id','authorizing_event_id','action','issued_at','expires_at']::text[] END;
 v:=convert_from(p_bytes,'UTF8')::jsonb;
 IF jsonb_typeof(v)<>'array' OR jsonb_array_length(v)<>cardinality(k) THEN RAISE EXCEPTION 'R35_BODY_DENIED'; END IF;
 SELECT jsonb_object_agg(k[j],v->(j-1)) INTO b FROM generate_subscripts(k,1) j;
 FOR i IN 1..cardinality(k) LOOP
  IF k[i] IN ('source_position','issued_at','expires_at') THEN
   IF jsonb_typeof(v->(i-1))<>'number' OR (v->>(i-1)) !~ '^[1-9][0-9]{0,15}$' OR (v->>(i-1))::numeric>9007199254740991 THEN RAISE EXCEPTION 'R35_BODY_DENIED'; END IF;
  ELSIF k[i]='seal_validation_sha256' AND p_kind='review' AND v->(i-1)='null'::jsonb THEN NULL;
  ELSIF jsonb_typeof(v->(i-1))<>'string' OR octet_length(v->>(i-1)) NOT BETWEEN 1 AND 256 THEN RAISE EXCEPTION 'R35_BODY_DENIED';
  END IF;
  IF right(k[i],7)='_sha256' AND NOT (k[i]='seal_validation_sha256' AND p_kind='review' AND v->(i-1)='null'::jsonb) AND coalesce(v->>(i-1),'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R35_BODY_DENIED'; END IF;
 END LOOP;
 uuid_keys:=ARRAY['review_id','round_id','event_id','actor_binding_id','actor_persona_user_id','actor_civilization_session_id','actor_persona_session_id','authorizing_event_id'];
 IF p_kind='approval' THEN uuid_keys:=uuid_keys||ARRAY['approval_id','decision_id']; END IF;
 FOREACH x IN ARRAY uuid_keys LOOP
  IF b->>x !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR b->>x='00000000-0000-0000-0000-000000000000' THEN RAISE EXCEPTION 'R35_BODY_DENIED'; END IF;
 END LOOP;
 IF b->>'world' NOT IN ('business','game','governance','streaming','system') OR b->>'deployment' !~ '^[A-Za-z0-9._:-]{1,128}$' OR b->>'utc_day' !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' OR to_char((b->>'utc_day')::date,'YYYY-MM-DD') IS DISTINCT FROM b->>'utc_day' OR b->>'actor_civilization_id'<>btrim(b->>'actor_civilization_id') OR b->>'actor_civilization_id' ~ '[[:cntrl:]]' OR b->>'review_id'=b->>'round_id' OR (b->>'expires_at')::bigint<=(b->>'issued_at')::bigint OR (b->>'expires_at')::bigint-(b->>'issued_at')::bigint>120 THEN RAISE EXCEPTION 'R35_BODY_DENIED'; END IF;
 IF p_kind='review' THEN
  IF b->>'version'<>'persona-applied-delivery-review-v1' OR b->>'operation'<>'review_applied_delivery_reconciliation' OR b->>'action'<>'record_applied_delivery_review' OR b->>'finding'<>'applied_delivery_candidate_hold' THEN RAISE EXCEPTION 'R35_BODY_DENIED'; END IF;
 ELSE
  IF b->>'version'<>'persona-applied-delivery-resolution-approval-v1' OR b->>'operation'<>'approve_applied_delivery_reconciliation' OR b->>'action'<>'record_applied_delivery_reconciliation' OR (SELECT count(DISTINCT z) FROM unnest(ARRAY[b->>'review_id',b->>'round_id',b->>'approval_id',b->>'decision_id',b->>'authorizing_event_id']) z)<>5 THEN RAISE EXCEPTION 'R35_BODY_DENIED'; END IF;
 END IF;
 RETURN b;
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.evidence_body_v1(p_body jsonb) RETURNS jsonb LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$ SELECT jsonb_object_agg(k,p_body->k) FROM unnest(ARRAY['world','event_id','wire_sha256','utc_day','source_position','source_observation_sha256','receiver_observation_sha256','original_signature_observation_sha256','journal_sha256','outbox_sha256','receipts_sha256','reservations_sha256','reviewed_receipt_sha256','receiver_event_sha256','receiver_commit_sha256','receiver_authority_sha256','receiver_acceptance_sha256','policy_sha256','target_sha256','seal_validation_sha256']::text[]) k $f$;
CREATE TABLE persona_applied_delivery_admin.applied_delivery_review_v1(
 review_id uuid PRIMARY KEY, round_id uuid NOT NULL UNIQUE,
 canonical_bytes bytea NOT NULL CHECK(octet_length(canonical_bytes) BETWEEN 1 AND 16384), signature_bytes bytea NOT NULL CHECK(octet_length(signature_bytes)=64),
 source_envelope_bytes bytea NOT NULL CHECK(octet_length(source_envelope_bytes) BETWEEN 1 AND 393216), receiver_envelope_bytes bytea NOT NULL CHECK(octet_length(receiver_envelope_bytes) BETWEEN 1 AND 393216),
 seal_validation_bytes bytea CHECK(octet_length(seal_validation_bytes) BETWEEN 1 AND 4194304),
 body jsonb NOT NULL, signed_sha256 bytea NOT NULL UNIQUE CHECK(octet_length(signed_sha256)=32), evidence_sha256 bytea NOT NULL CHECK(octet_length(evidence_sha256)=32),
 review_receipt_sha256 bytea NOT NULL UNIQUE CHECK(octet_length(review_receipt_sha256)=32), recorded_at timestamptz NOT NULL,
 UNIQUE(review_id,review_receipt_sha256)
);
CREATE TABLE persona_applied_delivery_admin.applied_delivery_approval_v1(
 approval_id uuid PRIMARY KEY, decision_id uuid NOT NULL UNIQUE, review_id uuid NOT NULL UNIQUE,
 review_receipt_sha256 bytea NOT NULL CHECK(octet_length(review_receipt_sha256)=32),
 canonical_bytes bytea NOT NULL CHECK(octet_length(canonical_bytes) BETWEEN 1 AND 16384), signature_bytes bytea NOT NULL CHECK(octet_length(signature_bytes)=64),
 body jsonb NOT NULL, signed_sha256 bytea NOT NULL UNIQUE CHECK(octet_length(signed_sha256)=32), evidence_sha256 bytea NOT NULL CHECK(octet_length(evidence_sha256)=32), recorded_at timestamptz NOT NULL,
 FOREIGN KEY(review_id,review_receipt_sha256) REFERENCES persona_applied_delivery_admin.applied_delivery_review_v1(review_id,review_receipt_sha256) ON UPDATE RESTRICT ON DELETE RESTRICT
);
CREATE FUNCTION persona_applied_delivery_admin.prepare_review_row_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE b jsonb; s jsonb; r jsonb; side jsonb; key text; epoch bigint;
BEGIN
 IF current_user<>'persona_applied_delivery_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R35_STORAGE_WRITE_DENIED' USING ERRCODE='42501'; END IF;
 b:=persona_applied_delivery_admin.decode_signed_body_v1(NEW.canonical_bytes,'review');
 IF NEW.review_id IS DISTINCT FROM (b->>'review_id')::uuid OR NEW.round_id IS DISTINCT FROM (b->>'round_id')::uuid OR NEW.body IS NOT NULL OR NEW.signed_sha256 IS NOT NULL OR NEW.evidence_sha256 IS NOT NULL OR NEW.review_receipt_sha256 IS NOT NULL OR NEW.recorded_at IS NOT NULL THEN RAISE EXCEPTION 'R35_DERIVED_FIELDS_DENIED'; END IF;
 epoch:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF epoch<(b->>'issued_at')::bigint OR epoch>=(b->>'expires_at')::bigint THEN RAISE EXCEPTION 'R35_EXPIRED'; END IF;
 IF (b->>'seal_validation_sha256' IS NULL AND NEW.seal_validation_bytes IS NOT NULL) OR (b->>'seal_validation_sha256' IS NOT NULL AND (NEW.seal_validation_bytes IS NULL OR encode(sha256(NEW.seal_validation_bytes),'hex')<>b->>'seal_validation_sha256')) THEN RAISE EXCEPTION 'R35_SEAL_BYTES_DENIED'; END IF;
 s:=convert_from(NEW.source_envelope_bytes,'UTF8')::jsonb; r:=convert_from(NEW.receiver_envelope_bytes,'UTF8')::jsonb;
 FOREACH side IN ARRAY ARRAY[s,r] LOOP
  IF jsonb_typeof(side) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(side))<>2 OR NOT (side ?& ARRAY['body','signature']) OR jsonb_typeof(side->'body') IS DISTINCT FROM 'object' OR coalesce(side->>'signature','') !~ '^[A-Za-z0-9_-]{86}$' OR side->'body'->>'version' IS DISTINCT FROM 'applied-delivery-owner-observation-v1' OR coalesce(side->'body'->>'expires_at','') !~ '^[0-9]{1,12}$' OR (side->'body'->>'expires_at')::bigint<(b->>'expires_at')::bigint THEN RAISE EXCEPTION 'R35_OBSERVATION_LINK_DENIED'; END IF;
  FOREACH key IN ARRAY ARRAY['deployment','round_id','world','event_id','wire_sha256'] LOOP
   IF side->'body'->>key IS DISTINCT FROM b->>key THEN RAISE EXCEPTION 'R35_OBSERVATION_LINK_DENIED'; END IF;
  END LOOP;
 END LOOP;
 IF s->'body'->>'side' IS DISTINCT FROM 'source' OR r->'body'->>'side' IS DISTINCT FROM 'receiver' OR s->'body'->>'observation_sha256' IS DISTINCT FROM b->>'source_observation_sha256' OR r->'body'->>'observation_sha256' IS DISTINCT FROM b->>'receiver_observation_sha256' OR s->'body'->>'original_sha256' IS DISTINCT FROM b->>'original_signature_observation_sha256' OR encode(sha256(decode(s->'body'->>'observation_bytes_base64','base64')),'hex') IS DISTINCT FROM b->>'source_observation_sha256' OR encode(sha256(decode(r->'body'->>'observation_bytes_base64','base64')),'hex') IS DISTINCT FROM b->>'receiver_observation_sha256' OR encode(sha256(decode(s->'body'->>'original_bytes_base64','base64')),'hex') IS DISTINCT FROM b->>'original_signature_observation_sha256' THEN RAISE EXCEPTION 'R35_OBSERVATION_LINK_DENIED'; END IF;
 NEW.body:=b;
 NEW.signed_sha256:=sha256(convert_to(b->>'version','UTF8')||decode('00','hex')||NEW.canonical_bytes||NEW.signature_bytes);
 NEW.evidence_sha256:=sha256(convert_to(persona_applied_delivery_admin.evidence_body_v1(b)::text,'UTF8'));
 NEW.review_receipt_sha256:=sha256(convert_to('persona-applied-delivery-review-receipt-v1','UTF8')||decode('00','hex')||NEW.signed_sha256||sha256(NEW.source_envelope_bytes)||sha256(NEW.receiver_envelope_bytes));
 NEW.recorded_at:=clock_timestamp(); RETURN NEW;
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.prepare_approval_row_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE b jsonb; r persona_applied_delivery_admin.applied_delivery_review_v1%ROWTYPE; epoch bigint;
BEGIN
 IF current_user<>'persona_applied_delivery_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R35_STORAGE_WRITE_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO r FROM persona_applied_delivery_admin.applied_delivery_review_v1 WHERE review_id=NEW.review_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'R35_REVIEW_REQUIRED'; END IF;
 IF r.body->>'seal_validation_sha256' IS NULL OR r.seal_validation_bytes IS NULL THEN RAISE EXCEPTION 'R35_UNSEALED_APPROVAL_DENIED'; END IF;
 b:=persona_applied_delivery_admin.decode_signed_body_v1(NEW.canonical_bytes,'approval');
 IF NEW.approval_id IS DISTINCT FROM (b->>'approval_id')::uuid OR NEW.decision_id IS DISTINCT FROM (b->>'decision_id')::uuid OR NEW.review_id IS DISTINCT FROM (b->>'review_id')::uuid OR NEW.review_receipt_sha256 IS DISTINCT FROM r.review_receipt_sha256 OR encode(NEW.review_receipt_sha256,'hex') IS DISTINCT FROM b->>'review_receipt_sha256' OR NEW.body IS NOT NULL OR NEW.signed_sha256 IS NOT NULL OR NEW.evidence_sha256 IS NOT NULL OR NEW.recorded_at IS NOT NULL THEN RAISE EXCEPTION 'R35_APPROVAL_LINK_DENIED'; END IF;
 epoch:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF epoch<(b->>'issued_at')::bigint OR epoch>=(b->>'expires_at')::bigint OR (b->>'issued_at')::bigint<(r.body->>'issued_at')::bigint OR (b->>'expires_at')::bigint>(r.body->>'expires_at')::bigint OR b->>'deployment' IS DISTINCT FROM r.body->>'deployment' OR b->>'round_id' IS DISTINCT FROM r.body->>'round_id' OR persona_applied_delivery_admin.evidence_body_v1(b) IS DISTINCT FROM persona_applied_delivery_admin.evidence_body_v1(r.body) OR b->>'actor_binding_id'=r.body->>'actor_binding_id' OR b->>'actor_civilization_id'=r.body->>'actor_civilization_id' OR b->>'actor_persona_user_id'=r.body->>'actor_persona_user_id' OR b->>'authorizing_event_id'=r.body->>'authorizing_event_id' OR b->>'signing_key_sha256'=r.body->>'signing_key_sha256' THEN RAISE EXCEPTION 'R35_APPROVAL_LINK_DENIED'; END IF;
 NEW.body:=b; NEW.signed_sha256:=sha256(convert_to(b->>'version','UTF8')||decode('00','hex')||NEW.canonical_bytes||NEW.signature_bytes); NEW.evidence_sha256:=r.evidence_sha256; NEW.recorded_at:=clock_timestamp(); RETURN NEW;
END $f$;
CREATE FUNCTION persona_applied_delivery_admin.reject_mutation_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$ BEGIN RAISE EXCEPTION 'R35_IMMUTABLE_HISTORY' USING ERRCODE='42501'; END $f$;
CREATE TRIGGER prepare_insert BEFORE INSERT ON persona_applied_delivery_admin.applied_delivery_review_v1 FOR EACH ROW EXECUTE FUNCTION persona_applied_delivery_admin.prepare_review_row_v1();
CREATE TRIGGER prepare_insert BEFORE INSERT ON persona_applied_delivery_admin.applied_delivery_approval_v1 FOR EACH ROW EXECUTE FUNCTION persona_applied_delivery_admin.prepare_approval_row_v1();
DO $acl$ DECLARE t text; BEGIN
 FOREACH t IN ARRAY ARRAY['applied_delivery_review_v1','applied_delivery_approval_v1'] LOOP
  EXECUTE format('ALTER TABLE persona_applied_delivery_admin.%I ENABLE ROW LEVEL SECURITY',t);
  EXECUTE format('ALTER TABLE persona_applied_delivery_admin.%I FORCE ROW LEVEL SECURITY',t);
  EXECUTE format('CREATE POLICY owner_read ON persona_applied_delivery_admin.%I FOR SELECT TO persona_applied_delivery_storage_owner_v1 USING (true)',t);
  EXECUTE format('CREATE POLICY owner_insert ON persona_applied_delivery_admin.%I FOR INSERT TO persona_applied_delivery_storage_owner_v1 WITH CHECK (true)',t);
  EXECUTE format('CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON persona_applied_delivery_admin.%I FOR EACH ROW EXECUTE FUNCTION persona_applied_delivery_admin.reject_mutation_v1()',t);
  EXECUTE format('CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON persona_applied_delivery_admin.%I FOR EACH STATEMENT EXECUTE FUNCTION persona_applied_delivery_admin.reject_mutation_v1()',t);
  EXECUTE format('REVOKE ALL ON TABLE persona_applied_delivery_admin.%I FROM PUBLIC',t);
 END LOOP;
END $acl$;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA persona_applied_delivery_admin FROM PUBLIC;
REVOKE ALL ON SCHEMA persona_applied_delivery_admin FROM PUBLIC;
DO $final$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE n.nspname='persona_applied_delivery_admin' AND c.relkind='r' AND a.grantee<>c.relowner) OR EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE n.nspname='persona_applied_delivery_admin' AND a.grantee<>p.proowner) THEN RAISE EXCEPTION 'R35_ACL_DENIED'; END IF;
END $final$;
COMMIT;
