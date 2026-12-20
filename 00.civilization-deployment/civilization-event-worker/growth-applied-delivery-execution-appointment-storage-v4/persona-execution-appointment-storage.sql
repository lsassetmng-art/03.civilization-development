-- R37C V4 storage only. No new LOGIN, GRANT, SECURITY DEFINER or runtime connection.
-- Execute only by the existing Persona appointment storage owner, inside the approved isolated migration.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $gate$
BEGIN
 IF current_user<>'persona_admin_storage_owner_v1' OR current_setting('persona_admin.execution_appointment_storage_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R37C_APPOINTMENT_INSTALL_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=current_user::regrole) THEN RAISE EXCEPTION 'R37C_APPOINTMENT_OWNER_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(124004,21001);
 LOCK TABLE persona_admin.appointment_event,persona_admin.appointment_operation_approval IN ACCESS EXCLUSIVE MODE;
 IF (SELECT count(*) FROM pg_class WHERE oid IN('persona_admin.appointment_event'::regclass,'persona_admin.appointment_operation_approval'::regclass) AND relowner=current_user::regrole AND relkind='r' AND relrowsecurity AND relforcerowsecurity)<>2
 OR (SELECT count(*) FROM pg_trigger WHERE tgrelid IN('persona_admin.appointment_event'::regclass,'persona_admin.appointment_operation_approval'::regclass) AND tgname IN('immutable_row','immutable_truncate') AND tgenabled='O' AND tgfoid='persona_admin.reject_appointment_mutation_v1()'::regprocedure)<>4
 OR NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='persona_admin.appointment_event'::regclass AND conname='appointment_event_role_code_v3_check' AND contype='c' AND convalidated AND pg_get_constraintdef(oid)='CHECK ((role_code = ANY (ARRAY[''appointment_admin''::text, ''growth_rule_admin''::text, ''quarantine_reviewer''::text, ''audit_reader''::text, ''quarantine_resolution_admin''::text, ''applied_delivery_reviewer''::text, ''applied_delivery_resolution_admin''::text])))')
 OR EXISTS(SELECT 1 FROM persona_admin.appointment_event WHERE role_code NOT IN ('appointment_admin','growth_rule_admin','quarantine_reviewer','audit_reader','quarantine_resolution_admin','applied_delivery_reviewer','applied_delivery_resolution_admin'))
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='persona_admin.find_unrevoked_appointment_v1(uuid,text,uuid,text)'::regprocedure AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='cdb518a72f5fd02bfa2d492fd785a50c')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='persona_admin.record_appointment_event_v1(jsonb)'::regprocedure AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='b920ac0a0b46507024e14592948f2cc3')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='persona_admin.record_applied_delivery_appointment_v3(jsonb)'::regprocedure AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='90799f9af113fb325a09f30a489ca255')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='persona_admin.record_resolution_appointment_v2(jsonb)'::regprocedure AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='0bca0e9cf3e8596e37e7ffd0723a6af1')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='integration.private_verify_persona_session_v1(jsonb)'::regprocedure AND prosecdef AND md5(prosrc)='375ba4ac3b8b9a4c316602b538b81972')
 OR NOT has_function_privilege(current_user,'integration.private_verify_persona_session_v1(jsonb)','EXECUTE') THEN RAISE EXCEPTION 'R37C_APPOINTMENT_BASELINE_DENIED'; END IF;
END $gate$;
-- Shared lineage remains the event truth; this is only the V4 signature and key extension.
CREATE TABLE persona_admin.execution_appointment_evidence_v4 (
 event_id uuid PRIMARY KEY REFERENCES persona_admin.appointment_event(event_id) DEFERRABLE INITIALLY DEFERRED,
 approval_ref uuid NOT NULL UNIQUE REFERENCES persona_admin.appointment_operation_approval(approval_ref),
 subject_operation_key_sha256 text NOT NULL CHECK(subject_operation_key_sha256 ~ '^[0-9a-f]{64}$'),
 body jsonb NOT NULL CHECK(jsonb_typeof(body)='object'),
 canonical_bytes bytea NOT NULL CHECK(octet_length(canonical_bytes) BETWEEN 1 AND 8192),
 signature_bytes bytea NOT NULL CHECK(octet_length(signature_bytes)=64),
 signed_sha256 text NOT NULL UNIQUE CHECK(signed_sha256=encode(sha256(canonical_bytes||signature_bytes),'hex')),
 CHECK(body->>'event_id' IS NOT DISTINCT FROM event_id::text),
 CHECK(body->>'approval_ref' IS NOT DISTINCT FROM approval_ref::text),
 CHECK(body->>'subject_operation_key_sha256' IS NOT DISTINCT FROM subject_operation_key_sha256)
);
ALTER TABLE persona_admin.execution_appointment_evidence_v4 ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_admin.execution_appointment_evidence_v4 FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_read ON persona_admin.execution_appointment_evidence_v4 FOR SELECT TO persona_admin_storage_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_admin.execution_appointment_evidence_v4 FOR INSERT TO persona_admin_storage_owner_v1 WITH CHECK(true);
CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON persona_admin.execution_appointment_evidence_v4 FOR EACH ROW EXECUTE FUNCTION persona_admin.reject_appointment_mutation_v1();
CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON persona_admin.execution_appointment_evidence_v4 FOR EACH STATEMENT EXECUTE FUNCTION persona_admin.reject_appointment_mutation_v1();
REVOKE ALL ON persona_admin.execution_appointment_evidence_v4 FROM PUBLIC;
-- Every new role event requires exact V4 evidence and a matching shared approval. Old events unchanged.
CREATE FUNCTION persona_admin.guard_execution_appointment_event_v4()
RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $body$
DECLARE e persona_admin.execution_appointment_evidence_v4%ROWTYPE; a persona_admin.appointment_operation_approval%ROWTYPE;
BEGIN
 IF NEW.role_code NOT IN ('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor') THEN RETURN NEW; END IF;
 IF current_user<>'persona_admin_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R37C_V4_WRITE_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(124004,21001);
 SELECT * INTO e FROM persona_admin.execution_appointment_evidence_v4 WHERE event_id=NEW.event_id AND approval_ref=NEW.approval_ref;
 IF NOT FOUND THEN RAISE EXCEPTION 'R37C_V4_EVIDENCE_REQUIRED' USING ERRCODE='42501'; END IF;
 SELECT * INTO a FROM persona_admin.appointment_operation_approval WHERE approval_ref=NEW.approval_ref AND event_id=NEW.event_id;
 IF NOT FOUND OR a.valid_until<=clock_timestamp() OR a.approved_event IS DISTINCT FROM (to_jsonb(NEW)-'recorded_at') OR a.signed_envelope->'body' IS DISTINCT FROM e.body
 OR NEW.approval_sha256 IS DISTINCT FROM encode(sha256(e.canonical_bytes),'hex') OR NEW.evidence_sha256 IS DISTINCT FROM e.signed_sha256 THEN RAISE EXCEPTION 'R37C_V4_APPROVAL_MISMATCH' USING ERRCODE='42501'; END IF;
 RETURN NEW;
END $body$;
CREATE TRIGGER execution_appointment_v4_guard BEFORE INSERT ON persona_admin.appointment_event FOR EACH ROW EXECUTE FUNCTION persona_admin.guard_execution_appointment_event_v4();
ALTER TABLE persona_admin.appointment_event ADD CONSTRAINT appointment_event_role_code_v4_check CHECK(role_code IN ('appointment_admin','growth_rule_admin','quarantine_reviewer','audit_reader','quarantine_resolution_admin','applied_delivery_reviewer','applied_delivery_resolution_admin','applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor')) NOT VALID;
ALTER TABLE persona_admin.appointment_event VALIDATE CONSTRAINT appointment_event_role_code_v4_check;
ALTER TABLE persona_admin.appointment_event DROP CONSTRAINT appointment_event_role_code_v3_check;
-- Internal owner-only validator. The future trusted service MUST verify Ed25519 and Civilization binding before use.
-- The DB checks the exact approved event, signed vector, signature bytes, hash, live Persona session and grantor.
CREATE FUNCTION persona_admin.require_execution_appointment_v4(p_event jsonb,p_envelope jsonb,p_bytes bytea,p_signature bytea,p_claims jsonb)
RETURNS timestamptz LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $body$
DECLARE b jsonb; domain_bytes bytea:=convert_to('persona-admin-applied-delivery-execution-appointment-v4','UTF8')||decode('00','hex'); expiry timestamptz; issued timestamptz; actor uuid;
BEGIN
 IF current_user<>'persona_admin_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR jsonb_typeof(p_event) IS DISTINCT FROM 'object' OR jsonb_typeof(p_envelope) IS DISTINCT FROM 'object' OR octet_length(p_envelope::text)>16384 OR (SELECT count(*) FROM jsonb_object_keys(p_envelope))<>2 OR NOT(p_envelope ?& ARRAY['body','signature']) OR p_bytes IS NULL OR octet_length(p_bytes)>8192 OR p_signature IS NULL OR octet_length(p_signature)<>64 OR jsonb_typeof(p_claims) IS DISTINCT FROM 'object' OR octet_length(p_claims::text)>4096 THEN RAISE EXCEPTION 'R37C_V4_INPUT_DENIED' USING ERRCODE='42501'; END IF;
 b:=p_envelope->'body';
 IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(b))<>20 OR NOT(b ?& ARRAY['version','deployment','key_sha256','event_id','event_kind','role_code','subject_binding_id','subject_civilization_id','subject_persona_user_id','actor_binding_id','actor_civilization_id','actor_persona_user_id','actor_civilization_session_id','actor_persona_session_id','authorizing_event_id','revokes_event_id','approval_ref','subject_operation_key_sha256','issued_at','expires_at'])
 OR b->>'version' IS DISTINCT FROM 'persona-admin-applied-delivery-execution-appointment-v4' OR coalesce(b->>'deployment','') !~ '^[A-Za-z0-9._:-]{1,128}$' OR coalesce(b->>'role_code','') NOT IN ('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor') OR coalesce(b->>'event_kind','') NOT IN ('appoint','revoke')
 OR coalesce(b->>'key_sha256','') !~ '^[0-9a-f]{64}$' OR coalesce(b->>'subject_operation_key_sha256','') !~ '^[0-9a-f]{64}$' OR b->>'key_sha256'=b->>'subject_operation_key_sha256'
 OR coalesce(b->>'issued_at','') !~ '^[0-9]{1,12}$' OR coalesce(b->>'expires_at','') !~ '^[0-9]{1,12}$'
 OR p_envelope->>'signature' IS DISTINCT FROM translate(rtrim(replace(encode(p_signature,'base64'),E'\n',''),'='),'+/','-_')
 OR substring(p_bytes FROM 1 FOR octet_length(domain_bytes)) IS DISTINCT FROM domain_bytes
 OR convert_from(substring(p_bytes FROM octet_length(domain_bytes)+1),'UTF8')::jsonb IS DISTINCT FROM jsonb_build_array(b->'version',b->'deployment',b->'key_sha256',b->'event_id',b->'event_kind',b->'role_code',b->'subject_binding_id',b->'subject_civilization_id',b->'subject_persona_user_id',b->'actor_binding_id',b->'actor_civilization_id',b->'actor_persona_user_id',b->'actor_civilization_session_id',b->'actor_persona_session_id',b->'authorizing_event_id',b->'revokes_event_id',b->'approval_ref',b->'subject_operation_key_sha256',b->'issued_at',b->'expires_at')
 OR p_event IS DISTINCT FROM ((b-ARRAY['version','deployment','key_sha256','subject_operation_key_sha256','issued_at','expires_at'])||jsonb_build_object('approval_sha256',encode(sha256(p_bytes),'hex'),'evidence_sha256',encode(sha256(p_bytes||p_signature),'hex')))
 THEN RAISE EXCEPTION 'R37C_V4_BYTES_DENIED' USING ERRCODE='42501'; END IF;
 IF (b->>'event_kind'='appoint' AND b->'revokes_event_id' IS DISTINCT FROM 'null'::jsonb) OR (b->>'event_kind'='revoke' AND b->>'revokes_event_id' IS NULL)
 OR b->>'subject_binding_id' IS NOT DISTINCT FROM b->>'actor_binding_id' OR b->>'subject_civilization_id' IS NOT DISTINCT FROM b->>'actor_civilization_id' OR b->>'subject_persona_user_id' IS NOT DISTINCT FROM b->>'actor_persona_user_id'
 OR b->>'event_id' IN (b->>'approval_ref',b->>'authorizing_event_id') OR b->>'approval_ref'=b->>'authorizing_event_id' THEN RAISE EXCEPTION 'R37C_V4_SUBJECT_DENIED' USING ERRCODE='42501'; END IF;
 issued:=to_timestamp((b->>'issued_at')::double precision); expiry:=to_timestamp((b->>'expires_at')::double precision);
 IF issued>clock_timestamp() OR expiry<=clock_timestamp() OR expiry<=issued OR expiry>issued+interval '300 seconds' THEN RAISE EXCEPTION 'R37C_V4_EXPIRY_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='integration.private_verify_persona_session_v1(jsonb)'::regprocedure AND prosecdef AND md5(prosrc)='375ba4ac3b8b9a4c316602b538b81972') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='persona_admin.find_unrevoked_appointment_v1(uuid,text,uuid,text)'::regprocedure AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='cdb518a72f5fd02bfa2d492fd785a50c') THEN RAISE EXCEPTION 'R37C_V4_RUNTIME_DRIFT' USING ERRCODE='42501'; END IF;
 IF p_claims->>'aal' IS DISTINCT FROM 'aal2' OR p_claims->>'sub' IS DISTINCT FROM b->>'actor_persona_user_id' OR p_claims->>'session_id' IS DISTINCT FROM b->>'actor_persona_session_id' OR integration.private_verify_persona_session_v1(p_claims) IS DISTINCT FROM (b->>'actor_persona_user_id')::uuid THEN RAISE EXCEPTION 'R37C_V4_SESSION_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(124004,21001);
 actor:=persona_admin.find_unrevoked_appointment_v1((b->>'actor_binding_id')::uuid,b->>'actor_civilization_id',(b->>'actor_persona_user_id')::uuid,'appointment_admin');
 IF actor IS NULL OR actor IS DISTINCT FROM (b->>'authorizing_event_id')::uuid OR expiry<=clock_timestamp() THEN RAISE EXCEPTION 'R37C_V4_GRANTOR_DENIED' USING ERRCODE='42501'; END IF;
 RETURN expiry;
END $body$;
CREATE FUNCTION persona_admin.prepare_execution_appointment_v4(p_event jsonb,p_envelope jsonb,p_bytes bytea,p_signature bytea,p_claims jsonb)
RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $body$
DECLARE expiry timestamptz;
BEGIN
 expiry:=persona_admin.require_execution_appointment_v4(p_event,p_envelope,p_bytes,p_signature,p_claims);
 IF EXISTS(SELECT 1 FROM persona_admin.appointment_event WHERE event_id=(p_event->>'event_id')::uuid OR approval_ref=(p_event->>'approval_ref')::uuid) THEN RAISE EXCEPTION 'R37C_V4_APPROVAL_CONSUMED' USING ERRCODE='42501'; END IF;
 INSERT INTO persona_admin.appointment_operation_approval(approval_ref,event_id,approved_event,signed_envelope,valid_until) VALUES((p_event->>'approval_ref')::uuid,(p_event->>'event_id')::uuid,p_event,p_envelope,expiry);
 RETURN (p_event->>'approval_ref')::uuid;
END $body$;
CREATE FUNCTION persona_admin.record_execution_appointment_v4(p_event jsonb,p_envelope jsonb,p_bytes bytea,p_signature bytea,p_claims jsonb)
RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $body$
DECLARE expiry timestamptz; a persona_admin.appointment_operation_approval%ROWTYPE; x persona_admin.appointment_event%ROWTYPE; target persona_admin.appointment_event%ROWTYPE; target_key text;
BEGIN
 expiry:=persona_admin.require_execution_appointment_v4(p_event,p_envelope,p_bytes,p_signature,p_claims);
 SELECT * INTO x FROM jsonb_populate_record(NULL::persona_admin.appointment_event,p_event);
 SELECT * INTO a FROM persona_admin.appointment_operation_approval WHERE approval_ref=x.approval_ref;
 IF NOT FOUND OR a.event_id IS DISTINCT FROM x.event_id OR a.approved_event IS DISTINCT FROM p_event OR a.signed_envelope IS DISTINCT FROM p_envelope OR a.valid_until IS DISTINCT FROM expiry OR a.valid_until<=clock_timestamp() OR EXISTS(SELECT 1 FROM persona_admin.appointment_event WHERE event_id=x.event_id OR approval_ref=x.approval_ref OR approval_sha256=x.approval_sha256 OR evidence_sha256=x.evidence_sha256) THEN RAISE EXCEPTION 'R37C_V4_APPROVAL_NOT_EXECUTABLE' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM persona_admin.appointment_event h WHERE (h.subject_binding_id=x.subject_binding_id OR h.subject_civilization_id=x.subject_civilization_id OR h.subject_persona_user_id=x.subject_persona_user_id) AND (h.subject_binding_id,h.subject_civilization_id,h.subject_persona_user_id) IS DISTINCT FROM (x.subject_binding_id,x.subject_civilization_id,x.subject_persona_user_id)) THEN RAISE EXCEPTION 'R37C_V4_IDENTITY_CONFLICT' USING ERRCODE='42501'; END IF;
 IF x.event_kind='appoint' THEN
  IF EXISTS(SELECT 1 FROM persona_admin.appointment_event h WHERE h.event_kind IN ('appoint','bootstrap') AND h.subject_persona_user_id=x.subject_persona_user_id AND h.role_code=x.role_code AND NOT EXISTS(SELECT 1 FROM persona_admin.appointment_event r WHERE r.revokes_event_id=h.event_id)) THEN RAISE EXCEPTION 'R37C_V4_ACTIVE_EXISTS' USING ERRCODE='42501'; END IF;
 ELSE
  SELECT * INTO target FROM persona_admin.appointment_event h WHERE h.event_id=x.revokes_event_id AND h.event_kind='appoint' AND h.role_code=x.role_code AND (h.subject_binding_id,h.subject_civilization_id,h.subject_persona_user_id)=(x.subject_binding_id,x.subject_civilization_id,x.subject_persona_user_id) AND NOT EXISTS(SELECT 1 FROM persona_admin.appointment_event r WHERE r.revokes_event_id=h.event_id);
  IF NOT FOUND THEN RAISE EXCEPTION 'R37C_V4_REVOKE_TARGET_DENIED' USING ERRCODE='42501'; END IF;
  SELECT subject_operation_key_sha256 INTO target_key FROM persona_admin.execution_appointment_evidence_v4 WHERE event_id=target.event_id;
  IF target_key IS DISTINCT FROM p_envelope->'body'->>'subject_operation_key_sha256' THEN RAISE EXCEPTION 'R37C_V4_REVOKE_KEY_DENIED' USING ERRCODE='42501'; END IF;
 END IF;
 INSERT INTO persona_admin.execution_appointment_evidence_v4(event_id,approval_ref,subject_operation_key_sha256,body,canonical_bytes,signature_bytes,signed_sha256) VALUES(x.event_id,x.approval_ref,p_envelope->'body'->>'subject_operation_key_sha256',p_envelope->'body',p_bytes,p_signature,x.evidence_sha256);
 INSERT INTO persona_admin.appointment_event(event_id,event_kind,role_code,subject_binding_id,subject_civilization_id,subject_persona_user_id,actor_binding_id,actor_civilization_id,actor_persona_user_id,actor_civilization_session_id,actor_persona_session_id,authorizing_event_id,revokes_event_id,approval_ref,approval_sha256,evidence_sha256,recorded_at) VALUES(x.event_id,x.event_kind,x.role_code,x.subject_binding_id,x.subject_civilization_id,x.subject_persona_user_id,x.actor_binding_id,x.actor_civilization_id,x.actor_persona_user_id,x.actor_civilization_session_id,x.actor_persona_session_id,x.authorizing_event_id,x.revokes_event_id,x.approval_ref,x.approval_sha256,x.evidence_sha256,clock_timestamp());
 IF expiry<=clock_timestamp() THEN RAISE EXCEPTION 'R37C_V4_EXPIRY_DENIED' USING ERRCODE='42501'; END IF;
 RETURN x.event_id;
END $body$;
CREATE FUNCTION persona_admin.find_execution_appointment_v4(p_binding uuid,p_civilization text,p_user uuid,p_role text,p_operation_key_sha256 text)
RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $body$
DECLARE result uuid;
BEGIN
 IF current_user<>'persona_admin_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR p_binding IS NULL OR p_civilization IS NULL OR p_user IS NULL OR p_role IS NULL OR p_role NOT IN ('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor') OR coalesce(p_operation_key_sha256,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37C_V4_LOOKUP_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(124004,21001);
 SELECT h.event_id INTO STRICT result FROM persona_admin.appointment_event h JOIN persona_admin.execution_appointment_evidence_v4 e ON e.event_id=h.event_id WHERE h.event_kind='appoint' AND (h.subject_binding_id,h.subject_civilization_id,h.subject_persona_user_id,h.role_code)=(p_binding,p_civilization,p_user,p_role) AND e.subject_operation_key_sha256=p_operation_key_sha256 AND NOT EXISTS(SELECT 1 FROM persona_admin.appointment_event r WHERE r.revokes_event_id=h.event_id);
 RETURN result;
EXCEPTION WHEN no_data_found THEN RETURN NULL;
END $body$;
REVOKE ALL ON FUNCTION persona_admin.guard_execution_appointment_event_v4(),persona_admin.require_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb),persona_admin.prepare_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb),persona_admin.record_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb),persona_admin.find_execution_appointment_v4(uuid,text,uuid,text,text) FROM PUBLIC;
DO $acl$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid='persona_admin.execution_appointment_evidence_v4'::regclass AND a.grantee<>c.relowner)
 OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN('persona_admin.guard_execution_appointment_event_v4()'::regprocedure,'persona_admin.require_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure,'persona_admin.prepare_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure,'persona_admin.record_execution_appointment_v4(jsonb,jsonb,bytea,bytea,jsonb)'::regprocedure,'persona_admin.find_execution_appointment_v4(uuid,text,uuid,text,text)'::regprocedure) AND (a.grantee<>p.proowner OR p.prosecdef)) THEN RAISE EXCEPTION 'R37C_V4_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
