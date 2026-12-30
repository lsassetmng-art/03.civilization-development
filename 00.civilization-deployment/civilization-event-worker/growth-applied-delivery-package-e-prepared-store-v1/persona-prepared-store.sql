-- Separately approved Persona PG17 install; no changes to existing claim or business tables.
-- Run once as superuser, with the three dedicated NOLOGIN roles already provisioned.
BEGIN;
SET LOCAL search_path=pg_catalog;
DO $gate$ BEGIN
 IF current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999
 OR current_setting('server_encoding')<>'UTF8'
 OR current_setting('transaction_isolation')<>'read committed'
 OR current_setting('r37e.prepared_store_install_approved',true) IS DISTINCT FROM 'yes'
 OR current_user<>session_user OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper)
 OR to_regnamespace('persona_r37e_prepared') IS NOT NULL
 OR (SELECT count(*) FROM pg_roles WHERE rolname IN ('r37e_prepared_owner_v1','r37e_prepared_writer_v1','r37e_prepared_reader_v1') AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)<>3
 OR EXISTS(SELECT 1 FROM pg_default_acl a JOIN pg_roles r ON r.oid=a.defaclrole WHERE r.rolname IN ('r37e_prepared_owner_v1','r37e_prepared_writer_v1','r37e_prepared_reader_v1'))
 OR EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles r ON r.oid IN (m.member,m.roleid) WHERE r.rolname IN ('r37e_prepared_owner_v1','r37e_prepared_writer_v1','r37e_prepared_reader_v1')) THEN
  RAISE EXCEPTION 'R37E_PREPARED_INSTALL_DENIED' USING ERRCODE='42501';
 END IF;
END; $gate$;
CREATE SCHEMA persona_r37e_prepared AUTHORIZATION r37e_prepared_owner_v1;
REVOKE ALL ON SCHEMA persona_r37e_prepared FROM PUBLIC;
SET LOCAL ROLE r37e_prepared_owner_v1;
CREATE TABLE persona_r37e_prepared.plan_v1 (
 id uuid PRIMARY KEY CHECK(id<>'00000000-0000-0000-0000-000000000000'::uuid),
 deployment text NOT NULL CHECK(deployment~'^[A-Za-z0-9._:-]{1,128}$'),
 kind text NOT NULL CHECK(kind IN ('normal','grant','execute')),
 expires_at bigint NOT NULL CHECK(expires_at>0),
 scope jsonb NOT NULL CHECK(jsonb_typeof(scope)='object'),
 raw text NOT NULL CHECK(octet_length(raw) BETWEEN 1 AND 16777216),
 sha256 text NOT NULL CHECK(sha256~'^[0-9a-f]{64}$' AND sha256=encode(pg_catalog.sha256(convert_to(raw,'UTF8')),'hex')),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 recorded_xid xid8 NOT NULL DEFAULT pg_current_xact_id()
);
CREATE TABLE persona_r37e_prepared.proof_v1 (
 id uuid PRIMARY KEY REFERENCES persona_r37e_prepared.plan_v1(id),
 raw text NOT NULL CHECK(octet_length(raw) BETWEEN 1 AND 16777216),
 sha256 text NOT NULL CHECK(sha256~'^[0-9a-f]{64}$' AND sha256=encode(pg_catalog.sha256(convert_to(raw,'UTF8')),'hex')),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 recorded_xid xid8 NOT NULL DEFAULT pg_current_xact_id()
);
ALTER TABLE persona_r37e_prepared.plan_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37e_prepared.plan_v1 FORCE ROW LEVEL SECURITY;
ALTER TABLE persona_r37e_prepared.proof_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37e_prepared.proof_v1 FORCE ROW LEVEL SECURITY;
CREATE POLICY plan_insert ON persona_r37e_prepared.plan_v1 FOR INSERT TO r37e_prepared_owner_v1 WITH CHECK(true);
CREATE POLICY plan_select ON persona_r37e_prepared.plan_v1 FOR SELECT TO r37e_prepared_owner_v1 USING(true);
CREATE POLICY proof_insert ON persona_r37e_prepared.proof_v1 FOR INSERT TO r37e_prepared_owner_v1 WITH CHECK(true);
CREATE POLICY proof_select ON persona_r37e_prepared.proof_v1 FOR SELECT TO r37e_prepared_owner_v1 USING(true);
REVOKE ALL ON ALL TABLES IN SCHEMA persona_r37e_prepared FROM PUBLIC,r37e_prepared_writer_v1,r37e_prepared_reader_v1;
CREATE FUNCTION persona_r37e_prepared.immutable_v1() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $$
BEGIN RAISE EXCEPTION 'R37E_PREPARED_IMMUTABLE' USING ERRCODE='42501'; END; $$;
CREATE TRIGGER plan_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON persona_r37e_prepared.plan_v1 FOR EACH STATEMENT EXECUTE FUNCTION persona_r37e_prepared.immutable_v1();
CREATE TRIGGER proof_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON persona_r37e_prepared.proof_v1 FOR EACH STATEMENT EXECUTE FUNCTION persona_r37e_prepared.immutable_v1();
CREATE FUNCTION persona_r37e_prepared.epoch_v1() RETURNS bigint LANGUAGE sql VOLATILE SET search_path=pg_catalog AS $$ SELECT floor(extract(epoch FROM clock_timestamp()))::bigint $$;
CREATE FUNCTION persona_r37e_prepared.keys_v1(v jsonb,ks text[]) RETURNS boolean LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $$
 SELECT CASE WHEN jsonb_typeof(v)='object' THEN v ?& ks AND NOT EXISTS(SELECT 1 FROM jsonb_object_keys(v) k WHERE NOT(k=ANY(ks))) ELSE false END; $$;
CREATE FUNCTION persona_r37e_prepared.scope_v1(b jsonb,k text) RETURNS jsonb LANGUAGE sql IMMUTABLE SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('binding_id',b->'actor_binding_id','civilization_id',b->'actor_civilization_id','persona_user_id',b->'actor_persona_user_id','appointment_id',b->'actor_appointment_id','operation_key_sha256',b->'actor_operation_key_sha256','civilization_session_id',b->'actor_civilization_session_id','persona_session_id',b->'actor_persona_session_id','role',CASE k WHEN 'normal' THEN 'applied_delivery_consumer' WHEN 'grant' THEN 'applied_delivery_recovery_authorizer' WHEN 'execute' THEN 'applied_delivery_recovery_executor' END) $$;
-- Private helper: grant must already be recorded, not merely included in the new operation.
CREATE FUNCTION persona_r37e_prepared.grant_v1(b jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SET search_path=pg_catalog AS $$
DECLARE p record; g jsonb; d text;
BEGIN
 SELECT a.raw AS plan_raw,z.raw AS proof_raw INTO STRICT p FROM persona_r37e_prepared.plan_v1 a JOIN persona_r37e_prepared.proof_v1 z USING(id)
 WHERE a.id=(b->>'grant_id')::uuid AND a.kind='grant' AND a.deployment=b->>'deployment' AND a.expires_at>persona_r37e_prepared.epoch_v1() AND a.expires_at>=(b->>'expires_at')::bigint;
 g:=p.proof_raw::jsonb;
 d:=encode(pg_catalog.sha256(decode(p.plan_raw::jsonb->>'canonical_bytes_hex','hex')||decode(translate(g->>'signature','-_','+/')||'==','base64')),'hex');
 IF d IS DISTINCT FROM b->>'grant_signed_sha256' THEN RAISE EXCEPTION 'R37E_PREPARED_GRANT_DENIED' USING ERRCODE='42501'; END IF;
 RETURN g;
END; $$;
CREATE FUNCTION persona_r37e_prepared.put_plan_v1(p_id uuid,p_dep text,p_kind text,p_exp bigint,p_raw text,p_sha text) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE t bigint:=persona_r37e_prepared.epoch_v1(); v jsonb; b jsonb; s jsonb; n bigint;
BEGIN
 IF p_id IS NULL OR p_id='00000000-0000-0000-0000-000000000000'::uuid OR p_dep IS NULL OR p_dep!~'^[A-Za-z0-9._:-]{1,128}$' OR p_kind IS NULL OR p_kind NOT IN ('normal','grant','execute') OR p_exp IS NULL OR p_exp<=t OR p_exp>t+120 OR p_raw IS NULL OR octet_length(p_raw) NOT BETWEEN 1 AND 16777216 OR p_sha IS DISTINCT FROM encode(pg_catalog.sha256(convert_to(p_raw,'UTF8')),'hex') THEN RAISE EXCEPTION 'R37E_PREPARED_PLAN_DENIED' USING ERRCODE='42501'; END IF;
 v:=p_raw::jsonb; b:=v->'body'; s:=persona_r37e_prepared.scope_v1(b,p_kind);
 IF persona_r37e_prepared.keys_v1(v,ARRAY['kind','body','canonical_bytes_hex','canonical_sha256','execution_authorized','retry_allowed','release']) IS DISTINCT FROM true
 OR v->>'kind' IS DISTINCT FROM p_kind OR v->'execution_authorized' IS DISTINCT FROM 'false'::jsonb OR v->'retry_allowed' IS DISTINCT FROM 'false'::jsonb OR v->'release' IS DISTINCT FROM 'false'::jsonb
 OR persona_r37e_prepared.keys_v1(b,CASE p_kind
  WHEN 'normal' THEN ARRAY['version','operation_id','signing_key_sha256','deployment','intent_id','approval_id','decision_id','review_id','round_id','world','event_id','wire_sha256','utc_day','source_position','approval_signed_sha256','review_receipt_sha256','seal_validation_sha256','source_observation_sha256','receiver_observation_sha256','stage','observed_state','prior_row_sha256','prior_signed_sha256','reobservation_sha256','actor_binding_id','actor_civilization_id','actor_persona_user_id','actor_appointment_id','actor_operation_key_sha256','actor_civilization_session_id','actor_persona_session_id','issued_at','expires_at']
  WHEN 'grant' THEN ARRAY['version','grant_id','signing_key_sha256','deployment','intent_id','approval_id','decision_id','review_id','round_id','world','event_id','wire_sha256','utc_day','source_position','approval_signed_sha256','review_receipt_sha256','seal_validation_sha256','source_observation_sha256','receiver_observation_sha256','stage','observed_state','prior_row_sha256','prior_signed_sha256','reobservation_sha256','actor_binding_id','actor_civilization_id','actor_persona_user_id','actor_appointment_id','actor_operation_key_sha256','actor_civilization_session_id','actor_persona_session_id','executor_binding_id','executor_civilization_id','executor_persona_user_id','executor_appointment_id','executor_operation_key_sha256','issued_at','expires_at']
  WHEN 'execute' THEN ARRAY['version','operation_id','grant_id','grant_signed_sha256','signing_key_sha256','deployment','intent_id','approval_id','decision_id','review_id','round_id','world','event_id','wire_sha256','utc_day','source_position','approval_signed_sha256','review_receipt_sha256','seal_validation_sha256','source_observation_sha256','receiver_observation_sha256','stage','observed_state','prior_row_sha256','prior_signed_sha256','reobservation_sha256','actor_binding_id','actor_civilization_id','actor_persona_user_id','actor_appointment_id','actor_operation_key_sha256','actor_civilization_session_id','actor_persona_session_id','issued_at','expires_at']
 END) IS DISTINCT FROM true OR b->>'deployment' IS DISTINCT FROM p_dep OR b->>(CASE WHEN p_kind='grant' THEN 'grant_id' ELSE 'operation_id' END) IS DISTINCT FROM p_id::text OR b->'expires_at' IS DISTINCT FROM to_jsonb(p_exp)
 OR jsonb_typeof(b->'issued_at') IS DISTINCT FROM 'number' OR (b->>'issued_at')::bigint>t OR p_exp-(b->>'issued_at')::bigint NOT BETWEEN 1 AND 120
 OR coalesce(v->>'canonical_bytes_hex','')!~'^[0-9a-f]+$' OR length(v->>'canonical_bytes_hex') NOT BETWEEN 2 AND 65536 OR length(v->>'canonical_bytes_hex')%2<>0
 OR v->>'canonical_sha256' IS DISTINCT FROM encode(pg_catalog.sha256(decode(v->>'canonical_bytes_hex','hex')),'hex')
 OR EXISTS(SELECT 1 FROM jsonb_each(s) x WHERE jsonb_typeof(x.value) IS DISTINCT FROM 'string') THEN RAISE EXCEPTION 'R37E_PREPARED_PLAN_DENIED' USING ERRCODE='42501'; END IF;
 IF p_kind='execute' THEN PERFORM persona_r37e_prepared.grant_v1(b); END IF;
 INSERT INTO persona_r37e_prepared.plan_v1(id,deployment,kind,expires_at,scope,raw,sha256) VALUES(p_id,p_dep,p_kind,p_exp,s,p_raw,p_sha) ON CONFLICT(id) DO NOTHING;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF p_exp<=persona_r37e_prepared.epoch_v1() THEN RAISE EXCEPTION 'R37E_PREPARED_EXPIRED' USING ERRCODE='42501'; END IF;
 RETURN n=1;
END; $$;
CREATE FUNCTION persona_r37e_prepared.put_proof_v1(p_id uuid,p_dep text,p_kind text,p_raw text,p_sha text) RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $$
DECLARE p record; v jsonb; q jsonb; e jsonb; n bigint;
BEGIN
 IF p_id IS NULL OR p_dep IS NULL OR p_kind IS NULL OR p_raw IS NULL OR octet_length(p_raw) NOT BETWEEN 1 AND 16777216 OR p_sha IS DISTINCT FROM encode(pg_catalog.sha256(convert_to(p_raw,'UTF8')),'hex') THEN RAISE EXCEPTION 'R37E_PREPARED_PROOF_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO STRICT p FROM persona_r37e_prepared.plan_v1 WHERE id=p_id AND deployment=p_dep AND kind=p_kind AND expires_at>persona_r37e_prepared.epoch_v1();
 v:=p_raw::jsonb;
 IF p_kind='grant' THEN e:=v;
 ELSE
  q:=v->'request'; e:=q->'operation';
  IF persona_r37e_prepared.keys_v1(v,ARRAY['request','prior_operation_id']) IS DISTINCT FROM true OR persona_r37e_prepared.keys_v1(q,ARRAY['operation','grant','observation_pair','observed_at','attestation']) IS DISTINCT FROM true OR jsonb_typeof(q->'observation_pair') IS DISTINCT FROM 'object'
  OR (p_kind='normal' AND (q->'grant' IS DISTINCT FROM 'null'::jsonb OR v->'prior_operation_id' IS DISTINCT FROM 'null'::jsonb))
  OR (p_kind='execute' AND q->'grant' IS DISTINCT FROM persona_r37e_prepared.grant_v1(p.raw::jsonb->'body')) THEN RAISE EXCEPTION 'R37E_PREPARED_PROOF_DENIED' USING ERRCODE='42501'; END IF;
 END IF;
 IF persona_r37e_prepared.keys_v1(e,ARRAY['body','signature']) IS DISTINCT FROM true OR e->'body' IS DISTINCT FROM p.raw::jsonb->'body' OR coalesce(e->>'signature','')!~'^[A-Za-z0-9_-]{86}$' THEN RAISE EXCEPTION 'R37E_PREPARED_PROOF_DENIED' USING ERRCODE='42501'; END IF;
 INSERT INTO persona_r37e_prepared.proof_v1(id,raw,sha256) VALUES(p_id,p_raw,p_sha) ON CONFLICT(id) DO NOTHING;
 GET DIAGNOSTICS n=ROW_COUNT;
 IF p.expires_at<=persona_r37e_prepared.epoch_v1() THEN RAISE EXCEPTION 'R37E_PREPARED_EXPIRED' USING ERRCODE='42501'; END IF;
 RETURN n=1;
END; $$;
CREATE FUNCTION persona_r37e_prepared.read_plan_v1(p_id uuid,p_dep text) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('raw',raw,'sha256',sha256) FROM persona_r37e_prepared.plan_v1 WHERE id=p_id AND deployment=p_dep AND expires_at>persona_r37e_prepared.epoch_v1() $$;
CREATE FUNCTION persona_r37e_prepared.read_proof_v1(p_id uuid,p_dep text) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('raw',z.raw,'sha256',z.sha256) FROM persona_r37e_prepared.plan_v1 a JOIN persona_r37e_prepared.proof_v1 z USING(id) WHERE a.id=p_id AND a.deployment=p_dep AND a.expires_at>persona_r37e_prepared.epoch_v1() $$;
CREATE FUNCTION persona_r37e_prepared.read_prepared_v1(p_id uuid,p_dep text,p_scope jsonb) RETURNS jsonb LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $$
 SELECT jsonb_build_object('raw',z.raw,'sha256',z.sha256) FROM persona_r37e_prepared.plan_v1 a JOIN persona_r37e_prepared.proof_v1 z USING(id) WHERE a.id=p_id AND a.deployment=p_dep AND a.scope=p_scope AND a.kind IN ('normal','execute') AND a.expires_at>persona_r37e_prepared.epoch_v1() $$;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA persona_r37e_prepared FROM PUBLIC,r37e_prepared_writer_v1,r37e_prepared_reader_v1;
GRANT USAGE ON SCHEMA persona_r37e_prepared TO r37e_prepared_writer_v1,r37e_prepared_reader_v1;
GRANT EXECUTE ON FUNCTION persona_r37e_prepared.put_plan_v1(uuid,text,text,bigint,text,text),persona_r37e_prepared.put_proof_v1(uuid,text,text,text,text),persona_r37e_prepared.read_plan_v1(uuid,text),persona_r37e_prepared.read_proof_v1(uuid,text) TO r37e_prepared_writer_v1;
GRANT EXECUTE ON FUNCTION persona_r37e_prepared.read_prepared_v1(uuid,text,jsonb) TO r37e_prepared_reader_v1;
RESET ROLE;
COMMIT;
