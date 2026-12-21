-- R37C registry storage v1. Apply only in a disposable PostgreSQL 17 fixture
-- after independent installation approval. No LOGIN, membership or service API grant.
BEGIN;
SET LOCAL search_path = pg_catalog;
SET LOCAL lock_timeout = '5s';
DO $gate$
DECLARE t regclass; cols text[]; expected text[]; p record;
BEGIN
 IF current_user <> 'postgres' OR current_setting('personaos.r37c_registry_storage_install_approved',true) IS DISTINCT FROM 'yes'
 OR current_setting('transaction_isolation') <> 'read committed'
 OR current_setting('server_version_num')::integer / 10000 <> 17
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND (rolsuper OR rolbypassrls))
 THEN RAISE EXCEPTION 'R37C_REGISTRY_INSTALL_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='persona_r37c_key_storage_owner_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid=to_regrole('persona_r37c_key_storage_owner_v1') OR member=to_regrole('persona_r37c_key_storage_owner_v1'))
 OR to_regnamespace('persona_r37c_keys') IS NOT NULL
 THEN RAISE EXCEPTION 'R37C_REGISTRY_OWNER_OR_SCHEMA_DENIED'; END IF;
END $gate$;
-- Disjoint bigint advisory lock namespace from existing two-int appointment lock.
SELECT pg_advisory_xact_lock(12400421002::bigint);
LOCK TABLE personaos.signing_key_registry, personaos.revocation_list IN ACCESS EXCLUSIVE MODE;
DO $baseline$
DECLARE t regclass; cols text[]; defs text[]; p record;
BEGIN
 FOREACH t IN ARRAY ARRAY['personaos.signing_key_registry'::regclass,'personaos.revocation_list'::regclass] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid=t AND relkind='r' AND relowner='postgres'::regrole AND relrowsecurity AND relforcerowsecurity AND NOT relispartition)
  OR EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid=t AND NOT tgisinternal)
  OR EXISTS(SELECT 1 FROM pg_inherits WHERE inhrelid=t OR inhparent=t)
  THEN RAISE EXCEPTION 'R37C_REGISTRY_RELATION_DRIFT'; END IF;
 END LOOP;
 SELECT array_agg(attname||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text ORDER BY attnum) INTO cols FROM pg_attribute WHERE attrelid='personaos.signing_key_registry'::regclass AND attnum>0 AND NOT attisdropped;
 IF cols IS DISTINCT FROM ARRAY['signing_key_id:text:true','root_signed_pubkey:text:false','is_enabled:boolean:true','created_at:timestamp with time zone:true','alg:text:false','public_key_base64:text:false','is_active:boolean:true','is_revoked:boolean:true','revoked_reason:text:false','revoked_at:timestamp with time zone:false'] THEN RAISE EXCEPTION 'R37C_REGISTRY_COLUMN_DRIFT'; END IF;
 SELECT array_agg(attname||':'||format_type(atttypid,atttypmod)||':'||attnotnull::text ORDER BY attnum) INTO cols FROM pg_attribute WHERE attrelid='personaos.revocation_list'::regclass AND attnum>0 AND NOT attisdropped;
 IF cols IS DISTINCT FROM ARRAY['revocation_id:uuid:true','kind:text:true','pack_id:uuid:false','signing_key_id:text:false','reason:text:true','revoked_at:timestamp with time zone:true'] THEN RAISE EXCEPTION 'R37C_REVOCATION_COLUMN_DRIFT'; END IF;
 SELECT array_agg(pg_get_constraintdef(oid) ORDER BY conname) INTO defs FROM pg_constraint WHERE conrelid='personaos.signing_key_registry'::regclass;
 IF defs IS DISTINCT FROM ARRAY['PRIMARY KEY (signing_key_id)'] THEN RAISE EXCEPTION 'R37C_REGISTRY_CONSTRAINT_DRIFT'; END IF;
 SELECT array_agg(pg_get_constraintdef(oid) ORDER BY conname) INTO defs FROM pg_constraint WHERE conrelid='personaos.revocation_list'::regclass;
 IF defs IS DISTINCT FROM ARRAY['CHECK ((kind = ANY (ARRAY[''PACK''::text, ''SIGNING_KEY''::text])))','PRIMARY KEY (revocation_id)'] THEN RAISE EXCEPTION 'R37C_REVOCATION_CONSTRAINT_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM pg_attribute WHERE attrelid IN ('personaos.signing_key_registry'::regclass,'personaos.revocation_list'::regclass) AND attacl IS NOT NULL)
 OR EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) a WHERE c.oid IN ('personaos.signing_key_registry'::regclass,'personaos.revocation_list'::regclass) AND (a.grantor<>'postgres'::regrole OR (a.grantee NOT IN ('postgres'::regrole,'service_role'::regrole) AND NOT (c.oid='personaos.revocation_list'::regclass AND a.grantee IN ('anon'::regrole,'authenticated'::regrole) AND a.privilege_type='SELECT' AND NOT a.is_grantable))))
 OR (SELECT count(*) FROM pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) a WHERE c.oid='personaos.signing_key_registry'::regclass)<>16
 OR (SELECT count(*) FROM pg_class c CROSS JOIN LATERAL aclexplode(c.relacl) a WHERE c.oid='personaos.revocation_list'::regclass)<>18
 THEN RAISE EXCEPTION 'R37C_REGISTRY_ACL_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='personaos.signing_key_registry'::regclass)
 OR (SELECT count(*) FROM pg_policy WHERE polrelid='personaos.revocation_list'::regclass)<>1
 OR NOT EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='personaos.revocation_list'::regclass AND polname='revocation_list_public_read' AND polcmd='r' AND polpermissive AND pg_get_expr(polqual,polrelid)='true' AND polwithcheck IS NULL AND cardinality(polroles)=2 AND polroles @> ARRAY['anon'::regrole::oid,'authenticated'::regrole::oid])
 THEN RAISE EXCEPTION 'R37C_REGISTRY_POLICY_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('personaos.register_signing_key(text,text,text,boolean)') AND proowner='postgres'::regrole AND NOT prosecdef AND proconfig IS NULL AND md5(prosrc)='84ffda988c7eb3cba8e6508bfec47df4')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('personaos.require_manifest_usable(text,text,integer)') AND proowner='postgres'::regrole AND NOT prosecdef AND md5(prosrc)='542d7d424f3f89b3477fc77f5383d807')
 THEN RAISE EXCEPTION 'R37C_REGISTRY_FUNCTION_DRIFT'; END IF;
 IF EXISTS(SELECT 1 FROM personaos.signing_key_registry WHERE left(signing_key_id,8)='r37c-v4:')
 OR EXISTS(SELECT 1 FROM personaos.revocation_list WHERE left(signing_key_id,8)='r37c-v4:')
 THEN RAISE EXCEPTION 'R37C_REGISTRY_RESERVED_PREFIX_COLLISION'; END IF;
END $baseline$;
CREATE SCHEMA persona_r37c_keys AUTHORIZATION persona_r37c_key_storage_owner_v1;
REVOKE ALL ON SCHEMA persona_r37c_keys FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA personaos TO persona_r37c_key_storage_owner_v1;
GRANT SELECT, INSERT ON personaos.signing_key_registry TO persona_r37c_key_storage_owner_v1;
GRANT UPDATE(is_enabled,is_active,is_revoked,revoked_reason,revoked_at), REFERENCES(signing_key_id) ON personaos.signing_key_registry TO persona_r37c_key_storage_owner_v1;
GRANT SELECT,INSERT ON personaos.revocation_list TO persona_r37c_key_storage_owner_v1;
GRANT REFERENCES(revocation_id) ON personaos.revocation_list TO persona_r37c_key_storage_owner_v1;
CREATE POLICY r37c_storage_registry_read_v1 ON personaos.signing_key_registry FOR SELECT TO persona_r37c_key_storage_owner_v1 USING (true);
CREATE POLICY r37c_storage_registry_insert_v1 ON personaos.signing_key_registry FOR INSERT TO persona_r37c_key_storage_owner_v1 WITH CHECK (left(signing_key_id,8)='r37c-v4:');
CREATE POLICY r37c_storage_registry_revoke_v1 ON personaos.signing_key_registry FOR UPDATE TO persona_r37c_key_storage_owner_v1 USING (left(signing_key_id,8)='r37c-v4:') WITH CHECK (left(signing_key_id,8)='r37c-v4:');
CREATE POLICY r37c_storage_revocation_read_v1 ON personaos.revocation_list FOR SELECT TO persona_r37c_key_storage_owner_v1 USING (true);
CREATE POLICY r37c_storage_revocation_insert_v1 ON personaos.revocation_list FOR INSERT TO persona_r37c_key_storage_owner_v1 WITH CHECK (left(signing_key_id,8)='r37c-v4:' AND kind='SIGNING_KEY' AND pack_id IS NULL);
-- Pure encoding helper, no owner escalation or data read. Unknown legacy encodings fail closed.
CREATE FUNCTION personaos.r37c_registry_fingerprint_v1(p_alg text,p_public text,p_root_signed text) RETURNS text
LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE d bytea; prefix bytea:=decode('302a300506032b6570032100','hex');
BEGIN
 IF p_alg IS NULL OR lower(p_alg)<>'ed25519' OR p_public IS NULL OR p_root_signed IS NOT NULL THEN RETURN NULL; END IF;
 IF p_public !~ '^[A-Za-z0-9+/]+={0,2}$' OR length(p_public)>64 THEN RETURN NULL; END IF;
 BEGIN d:=decode(p_public,'base64'); EXCEPTION WHEN invalid_parameter_value OR invalid_text_representation THEN RETURN NULL; END;
 IF encode(d,'base64')<>p_public THEN RETURN NULL; END IF;
 IF octet_length(d)=32 THEN d:=prefix||d; END IF;
 IF octet_length(d)<>44 OR substring(d FROM 1 FOR 12)<>prefix THEN RETURN NULL; END IF;
 RETURN encode(sha256(d),'hex');
END $f$;
REVOKE ALL ON FUNCTION personaos.r37c_registry_fingerprint_v1(text,text,text) FROM PUBLIC,anon,authenticated;
GRANT EXECUTE ON FUNCTION personaos.r37c_registry_fingerprint_v1(text,text,text) TO service_role,persona_r37c_key_storage_owner_v1;
SET LOCAL ROLE persona_r37c_key_storage_owner_v1;
CREATE TABLE persona_r37c_keys.authorization_consumption (
 authorization_id uuid PRIMARY KEY, management_operation_id uuid NOT NULL UNIQUE, key_binding_id uuid NOT NULL,
 operation text NOT NULL CHECK(operation IN ('ENROLL','REVOKE')),
 root_version bigint NOT NULL CHECK(root_version BETWEEN 1 AND 9007199254740991), root_fingerprint text NOT NULL CHECK(root_fingerprint ~ '^[0-9a-f]{64}$'),
 signed_bytes bytea NOT NULL CHECK(octet_length(signed_bytes) BETWEEN 1 AND 16384), signature bytea NOT NULL CHECK(octet_length(signature)=64),
 signed_sha256 text GENERATED ALWAYS AS (encode(sha256(signed_bytes||signature),'hex')) STORED,
 proof_bytes bytea, proof_signature bytea,
 proof_sha256 text GENERATED ALWAYS AS (encode(sha256(proof_bytes||proof_signature),'hex')) STORED,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK(authorization_id<>management_operation_id AND authorization_id<>key_binding_id AND management_operation_id<>key_binding_id),
 CHECK((operation='ENROLL' AND proof_bytes IS NOT NULL AND octet_length(proof_bytes) BETWEEN 1 AND 16384 AND proof_signature IS NOT NULL AND octet_length(proof_signature)=64) OR (operation='REVOKE' AND proof_bytes IS NULL AND proof_signature IS NULL))
);
CREATE TABLE persona_r37c_keys.key_binding (
 key_binding_id uuid PRIMARY KEY, signing_key_id text NOT NULL UNIQUE REFERENCES personaos.signing_key_registry(signing_key_id) DEFERRABLE INITIALLY DEFERRED,
 spki_sha256 text NOT NULL UNIQUE CHECK(spki_sha256 ~ '^[0-9a-f]{64}$'), deployment text NOT NULL CHECK(deployment ~ '^[A-Za-z0-9._:-]{1,128}$'),
 purpose text NOT NULL, role_code text NOT NULL, binding_id uuid NOT NULL, civilization_id text NOT NULL, persona_user_id uuid NOT NULL,
 enrollment_id uuid NOT NULL UNIQUE REFERENCES persona_r37c_keys.authorization_consumption(authorization_id), enrollment_evidence_sha256 text NOT NULL UNIQUE CHECK(enrollment_evidence_sha256 ~ '^[0-9a-f]{64}$'),
 valid_from_epoch bigint NOT NULL, valid_until_epoch bigint NOT NULL, recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK(signing_key_id ~ '^r37c-v4:[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' AND signing_key_id<>'r37c-v4:00000000-0000-0000-0000-000000000000'),
 CHECK(valid_from_epoch>0 AND valid_until_epoch>valid_from_epoch AND valid_until_epoch<=9007199254740991),
 CHECK((purpose='appointment_management' AND role_code='appointment_admin') OR (purpose='execution_operation' AND role_code IN ('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor')))
);
CREATE TABLE persona_r37c_keys.binding_revocation (
 key_binding_id uuid PRIMARY KEY REFERENCES persona_r37c_keys.key_binding(key_binding_id),
 revocation_id uuid NOT NULL UNIQUE REFERENCES persona_r37c_keys.authorization_consumption(authorization_id),
 registry_revocation_id uuid NOT NULL UNIQUE REFERENCES personaos.revocation_list(revocation_id) DEFERRABLE INITIALLY DEFERRED,
 revoked_at timestamptz NOT NULL,
 CHECK(revocation_id=registry_revocation_id)
);
ALTER TABLE persona_r37c_keys.authorization_consumption ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_keys.authorization_consumption FORCE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_keys.key_binding ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_keys.key_binding FORCE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_keys.binding_revocation ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_keys.binding_revocation FORCE ROW LEVEL SECURITY;
CREATE POLICY r37c_owner_read ON persona_r37c_keys.authorization_consumption FOR SELECT TO persona_r37c_key_storage_owner_v1 USING(true);
CREATE POLICY r37c_owner_insert ON persona_r37c_keys.authorization_consumption FOR INSERT TO persona_r37c_key_storage_owner_v1 WITH CHECK(true);
CREATE POLICY r37c_owner_read ON persona_r37c_keys.key_binding FOR SELECT TO persona_r37c_key_storage_owner_v1 USING(true);
CREATE POLICY r37c_owner_insert ON persona_r37c_keys.key_binding FOR INSERT TO persona_r37c_key_storage_owner_v1 WITH CHECK(true);
CREATE POLICY r37c_owner_read ON persona_r37c_keys.binding_revocation FOR SELECT TO persona_r37c_key_storage_owner_v1 USING(true);
CREATE POLICY r37c_owner_insert ON persona_r37c_keys.binding_revocation FOR INSERT TO persona_r37c_key_storage_owner_v1 WITH CHECK(true);
CREATE FUNCTION persona_r37c_keys.reject_mutation() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN RAISE EXCEPTION 'R37C_KEY_EVIDENCE_IMMUTABLE' USING ERRCODE='42501'; END $f$;
CREATE TRIGGER r37c_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON persona_r37c_keys.authorization_consumption FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_keys.reject_mutation();
CREATE TRIGGER r37c_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON persona_r37c_keys.key_binding FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_keys.reject_mutation();
CREATE TRIGGER r37c_immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON persona_r37c_keys.binding_revocation FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_keys.reject_mutation();
CREATE FUNCTION persona_r37c_keys.check_authorization_link() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN
 IF NEW.operation='ENROLL' THEN
  IF NOT EXISTS(SELECT 1 FROM persona_r37c_keys.key_binding b WHERE b.enrollment_id=NEW.authorization_id AND b.key_binding_id=NEW.key_binding_id) THEN RAISE EXCEPTION 'R37C_ENROLLMENT_ORPHAN'; END IF;
 ELSE
  IF NOT EXISTS(SELECT 1 FROM persona_r37c_keys.binding_revocation b WHERE b.revocation_id=NEW.authorization_id AND b.key_binding_id=NEW.key_binding_id) THEN RAISE EXCEPTION 'R37C_REVOCATION_ORPHAN'; END IF;
 END IF; RETURN NULL;
END $f$;
CREATE CONSTRAINT TRIGGER r37c_authorization_link AFTER INSERT ON persona_r37c_keys.authorization_consumption DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_keys.check_authorization_link();
CREATE FUNCTION persona_r37c_keys.check_revocation_link() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM persona_r37c_keys.key_binding b JOIN personaos.signing_key_registry k USING(signing_key_id) JOIN personaos.revocation_list r ON r.revocation_id=NEW.registry_revocation_id WHERE b.key_binding_id=NEW.key_binding_id AND k.is_revoked AND NOT k.is_active AND NOT k.is_enabled AND k.revoked_at=NEW.revoked_at AND k.revoked_reason='R37C_V4_KEY_REVOKED' AND r.signing_key_id=b.signing_key_id AND r.kind='SIGNING_KEY' AND r.pack_id IS NULL AND r.reason='R37C_V4_KEY_REVOKED' AND r.revoked_at=NEW.revoked_at) THEN RAISE EXCEPTION 'R37C_REVOCATION_INCOMPLETE'; END IF; RETURN NULL;
END $f$;
CREATE CONSTRAINT TRIGGER r37c_revocation_link AFTER INSERT ON persona_r37c_keys.binding_revocation DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_keys.check_revocation_link();
-- Invoker trigger. Legacy paths must not read the private evidence tables.
CREATE FUNCTION persona_r37c_keys.serialize_registry_write() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='TRUNCATE' THEN
  IF TG_TABLE_NAME='signing_key_registry' THEN
   IF EXISTS(SELECT 1 FROM personaos.signing_key_registry WHERE left(signing_key_id,8)='r37c-v4:') THEN RAISE EXCEPTION 'R37C_V4_TRUNCATE_DENIED'; END IF;
  ELSE
   IF EXISTS(SELECT 1 FROM personaos.revocation_list WHERE left(signing_key_id,8)='r37c-v4:') THEN RAISE EXCEPTION 'R37C_V4_TRUNCATE_DENIED'; END IF;
  END IF;
  RETURN NULL;
 END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 RETURN NULL;
END $f$;
CREATE FUNCTION persona_r37c_keys.guard_registry_row() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE old_v4 boolean:=false; new_v4 boolean:=false; fp text; changed boolean:=false;
BEGIN
 IF TG_OP<>'INSERT' THEN old_v4:=coalesce(left(OLD.signing_key_id,8)='r37c-v4:',false); END IF;
 IF TG_OP<>'DELETE' THEN new_v4:=coalesce(left(NEW.signing_key_id,8)='r37c-v4:',false); END IF;
 IF NOT old_v4 AND NOT new_v4 THEN
  IF TG_OP='INSERT' THEN changed:=true; ELSIF TG_OP='UPDATE' THEN changed:=(ROW(NEW.alg,NEW.public_key_base64,NEW.root_signed_pubkey) IS DISTINCT FROM ROW(OLD.alg,OLD.public_key_base64,OLD.root_signed_pubkey)); END IF;
  IF changed AND EXISTS(SELECT 1 FROM personaos.signing_key_registry WHERE left(signing_key_id,8)='r37c-v4:') THEN
   fp:=personaos.r37c_registry_fingerprint_v1(NEW.alg,NEW.public_key_base64,NEW.root_signed_pubkey);
   IF fp IS NULL OR EXISTS(SELECT 1 FROM personaos.signing_key_registry k WHERE left(k.signing_key_id,8)='r37c-v4:' AND personaos.r37c_registry_fingerprint_v1(k.alg,k.public_key_base64,k.root_signed_pubkey)=fp) THEN RAISE EXCEPTION 'R37C_LEGACY_KEY_COLLISION_OR_UNKNOWN'; END IF;
  END IF;
  IF TG_OP='DELETE' THEN RETURN OLD; END IF; RETURN NEW;
 END IF;
 IF current_user<>'persona_r37c_key_storage_owner_v1' OR TG_OP='DELETE' OR (TG_OP='UPDATE' AND (NOT old_v4 OR NOT new_v4)) THEN RAISE EXCEPTION 'R37C_V4_REGISTRY_WRITE_DENIED' USING ERRCODE='42501'; END IF;
 IF TG_OP='INSERT' THEN
  fp:=personaos.r37c_registry_fingerprint_v1(NEW.alg,NEW.public_key_base64,NEW.root_signed_pubkey);
  IF fp IS NULL OR NEW.alg<>'ed25519' OR octet_length(decode(NEW.public_key_base64,'base64'))<>44 OR NOT NEW.is_enabled OR NOT NEW.is_active OR NEW.is_revoked OR NEW.revoked_at IS NOT NULL OR NEW.revoked_reason IS NOT NULL
  OR NOT EXISTS(SELECT 1 FROM persona_r37c_keys.key_binding b WHERE b.signing_key_id=NEW.signing_key_id AND b.spki_sha256=fp)
  OR EXISTS(SELECT 1 FROM personaos.signing_key_registry k WHERE personaos.r37c_registry_fingerprint_v1(k.alg,k.public_key_base64,k.root_signed_pubkey) IS NULL OR personaos.r37c_registry_fingerprint_v1(k.alg,k.public_key_base64,k.root_signed_pubkey)=fp)
  THEN RAISE EXCEPTION 'R37C_V4_MATERIAL_OR_BINDING_DENIED'; END IF;
 ELSE
  IF ROW(NEW.signing_key_id,NEW.alg,NEW.public_key_base64,NEW.root_signed_pubkey,NEW.created_at) IS DISTINCT FROM ROW(OLD.signing_key_id,OLD.alg,OLD.public_key_base64,OLD.root_signed_pubkey,OLD.created_at)
  OR OLD.is_revoked OR NOT OLD.is_active OR NOT OLD.is_enabled OR NOT NEW.is_revoked OR NEW.is_active OR NEW.is_enabled OR NEW.revoked_reason IS DISTINCT FROM 'R37C_V4_KEY_REVOKED'
  OR NOT EXISTS(SELECT 1 FROM persona_r37c_keys.key_binding b JOIN persona_r37c_keys.binding_revocation r USING(key_binding_id) WHERE b.signing_key_id=NEW.signing_key_id AND r.revoked_at=NEW.revoked_at)
  THEN RAISE EXCEPTION 'R37C_V4_REGISTRY_MUTATION_DENIED'; END IF;
 END IF; RETURN NEW;
END $f$;
CREATE FUNCTION persona_r37c_keys.guard_revocation_row() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE old_v4 boolean:=false; new_v4 boolean:=false;
BEGIN
 IF TG_OP<>'INSERT' THEN old_v4:=coalesce(left(OLD.signing_key_id,8)='r37c-v4:',false); END IF;
 IF TG_OP<>'DELETE' THEN new_v4:=coalesce(left(NEW.signing_key_id,8)='r37c-v4:',false); END IF;
 IF NOT old_v4 AND NOT new_v4 THEN IF TG_OP='DELETE' THEN RETURN OLD; END IF; RETURN NEW; END IF;
 IF current_user<>'persona_r37c_key_storage_owner_v1' OR TG_OP<>'INSERT' THEN RAISE EXCEPTION 'R37C_V4_REVOCATION_WRITE_DENIED' USING ERRCODE='42501'; END IF;
 IF NEW.kind<>'SIGNING_KEY' OR NEW.pack_id IS NOT NULL OR NEW.reason<>'R37C_V4_KEY_REVOKED'
 OR NOT EXISTS(SELECT 1 FROM persona_r37c_keys.binding_revocation r JOIN persona_r37c_keys.key_binding b USING(key_binding_id) WHERE r.registry_revocation_id=NEW.revocation_id AND b.signing_key_id=NEW.signing_key_id AND r.revoked_at=NEW.revoked_at)
 THEN RAISE EXCEPTION 'R37C_V4_REVOCATION_EVIDENCE_DENIED'; END IF;
 RETURN NEW;
END $f$;
CREATE FUNCTION persona_r37c_keys.decode_body(p_raw bytea,p_domain text,p_count integer) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE prefix bytea:=convert_to(p_domain,'UTF8')||decode('00','hex'); b jsonb;
BEGIN
 IF p_raw IS NULL OR octet_length(p_raw)>16384 OR substring(p_raw FROM 1 FOR octet_length(prefix))<>prefix THEN RAISE EXCEPTION 'R37C_KEY_BODY_DOMAIN'; END IF;
 b:=convert_from(substring(p_raw FROM octet_length(prefix)+1),'UTF8')::jsonb;
 IF jsonb_typeof(b) IS DISTINCT FROM 'array' THEN RAISE EXCEPTION 'R37C_KEY_BODY_SHAPE'; END IF;
 IF jsonb_array_length(b)<>p_count OR b->>0 IS DISTINCT FROM p_domain THEN RAISE EXCEPTION 'R37C_KEY_BODY_SHAPE'; END IF;
 RETURN b;
END $f$;
CREATE FUNCTION persona_r37c_keys.require_uuid(p text) RETURNS uuid LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN IF p IS NULL OR p !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR p='00000000-0000-0000-0000-000000000000' THEN RAISE EXCEPTION 'R37C_KEY_UUID'; END IF; RETURN p::uuid; END $f$;
CREATE FUNCTION persona_r37c_keys.require_epoch(b jsonb,i integer) RETURNS bigint LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE n bigint;
BEGIN IF jsonb_typeof(b->i) IS DISTINCT FROM 'number' OR (b->>i) !~ '^[1-9][0-9]{0,15}$' THEN RAISE EXCEPTION 'R37C_KEY_EPOCH'; END IF; n:=(b->>i)::bigint; IF n>9007199254740991 THEN RAISE EXCEPTION 'R37C_KEY_EPOCH'; END IF; RETURN n; END $f$;
CREATE FUNCTION persona_r37c_keys.require_subject(b jsonb) RETURNS void LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE i integer;
BEGIN
 FOR i IN 0..9 LOOP IF jsonb_typeof(b->i) IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'R37C_KEY_SUBJECT_SHAPE'; END IF; END LOOP;
 PERFORM persona_r37c_keys.require_uuid(b->>2); PERFORM persona_r37c_keys.require_uuid(b->>7); PERFORM persona_r37c_keys.require_uuid(b->>9);
 IF (b->>1) !~ '^[A-Za-z0-9._:-]{1,128}$' OR left(b->>3,8)<>'r37c-v4:' OR (b->>4) !~ '^[0-9a-f]{64}$' OR btrim(b->>8)<>b->>8 OR octet_length(b->>8) NOT BETWEEN 1 AND 256 OR (b->>8) ~ '[[:cntrl:]]' OR NOT ((b->>5='appointment_management' AND b->>6='appointment_admin') OR (b->>5='execution_operation' AND b->>6 IN ('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor'))) THEN RAISE EXCEPTION 'R37C_KEY_SUBJECT'; END IF;
 PERFORM persona_r37c_keys.require_uuid(substring(b->>3 FROM 9));
END $f$;
CREATE FUNCTION persona_r37c_keys.require_authority(b jsonb,p_now bigint) RETURNS void LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE issued bigint; expires bigint;
BEGIN
 PERFORM persona_r37c_keys.require_subject(b);
 PERFORM persona_r37c_keys.require_epoch(b,14);
 IF jsonb_typeof(b->15) IS DISTINCT FROM 'string' OR (b->>15) !~ '^[0-9a-f]{64}$' OR b->>15=b->>4 THEN RAISE EXCEPTION 'R37C_KEY_ROOT'; END IF;
 issued:=persona_r37c_keys.require_epoch(b,16); expires:=persona_r37c_keys.require_epoch(b,17);
 IF expires<=issued OR expires-issued>120 OR p_now<issued OR p_now>=expires THEN RAISE EXCEPTION 'R37C_KEY_AUTHORIZATION_EXPIRED'; END IF;
END $f$;
-- Owner-only storage entry. Its caller must independently verify signatures, root and MFA/binding.
-- No service LOGIN or grant exists in this migration. Never use input digests as authorization.
CREATE FUNCTION persona_r37c_keys.store_verified_enrollment(p_signed bytea,p_sig bytea,p_proof bytea,p_proof_sig bytea,p_public text) RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE b jsonb; p jsonb; n bigint; binding uuid; a_id uuid; op_id uuid; start_epoch bigint; end_epoch bigint; i integer; ev text; fp text;
BEGIN
 IF current_user<>'persona_r37c_key_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR octet_length(p_sig) IS DISTINCT FROM 64 OR octet_length(p_proof_sig) IS DISTINCT FROM 64 THEN RAISE EXCEPTION 'R37C_KEY_STORAGE_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 b:=persona_r37c_keys.decode_body(p_signed,'persona-r37c-key-enrollment-v1',18); p:=persona_r37c_keys.decode_body(p_proof,'persona-r37c-key-possession-v1',12);
 PERFORM persona_r37c_keys.require_authority(b,n); PERFORM persona_r37c_keys.require_subject(p);
 FOR i IN 1..9 LOOP IF b->i IS DISTINCT FROM p->i THEN RAISE EXCEPTION 'R37C_KEY_PROOF_SUBJECT'; END IF; END LOOP;
 IF jsonb_typeof(b->12) IS DISTINCT FROM 'string' OR jsonb_typeof(b->13) IS DISTINCT FROM 'string' OR b->12 IS DISTINCT FROM p->10 OR p->>11 IS DISTINCT FROM encode(sha256(p_signed||p_sig),'hex') OR jsonb_typeof(p->11) IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'R37C_KEY_PROOF_LINK'; END IF;
 start_epoch:=persona_r37c_keys.require_epoch(b,10); end_epoch:=persona_r37c_keys.require_epoch(b,11);
 IF start_epoch>n OR end_epoch<=n THEN RAISE EXCEPTION 'R37C_KEY_VALIDITY'; END IF;
 binding:=persona_r37c_keys.require_uuid(b->>2); a_id:=persona_r37c_keys.require_uuid(b->>12); op_id:=persona_r37c_keys.require_uuid(b->>13);
 fp:=personaos.r37c_registry_fingerprint_v1('ed25519',p_public,NULL);
 IF fp IS NULL OR fp IS DISTINCT FROM b->>4 OR octet_length(decode(p_public,'base64'))<>44 THEN RAISE EXCEPTION 'R37C_KEY_PUBLIC_MATERIAL'; END IF;
 IF EXISTS(SELECT 1 FROM persona_r37c_keys.authorization_consumption WHERE authorization_id IN(a_id,op_id) OR management_operation_id IN(a_id,op_id)) THEN RAISE EXCEPTION 'R37C_KEY_AUTHORIZATION_REUSED'; END IF;
 ev:=encode(sha256(convert_to('persona-r37c-key-enrollment-evidence-v1','UTF8')||decode('00','hex')||sha256(p_signed||p_sig)||sha256(p_proof||p_proof_sig)),'hex');
 INSERT INTO persona_r37c_keys.authorization_consumption(authorization_id,management_operation_id,key_binding_id,operation,root_version,root_fingerprint,signed_bytes,signature,proof_bytes,proof_signature) VALUES(a_id,op_id,binding,'ENROLL',(b->>14)::bigint,b->>15,p_signed,p_sig,p_proof,p_proof_sig);
 INSERT INTO persona_r37c_keys.key_binding(key_binding_id,signing_key_id,spki_sha256,deployment,purpose,role_code,binding_id,civilization_id,persona_user_id,enrollment_id,enrollment_evidence_sha256,valid_from_epoch,valid_until_epoch) VALUES(binding,b->>3,fp,b->>1,b->>5,b->>6,(b->>7)::uuid,b->>8,(b->>9)::uuid,a_id,ev,start_epoch,end_epoch);
 INSERT INTO personaos.signing_key_registry(signing_key_id,root_signed_pubkey,is_enabled,created_at,alg,public_key_base64,is_active,is_revoked,revoked_reason,revoked_at) VALUES(b->>3,NULL,true,clock_timestamp(),'ed25519',p_public,true,false,NULL,NULL);
 -- Recheck clock after inserts; the service also rechecks independent authorization before commit.
 PERFORM persona_r37c_keys.require_authority(b,floor(extract(epoch FROM clock_timestamp()))::bigint);
 RETURN binding;
END $f$;
CREATE FUNCTION persona_r37c_keys.store_verified_revocation(p_signed bytea,p_sig bytea) RETURNS uuid LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE b jsonb; n bigint; t timestamptz; binding uuid; a_id uuid; op_id uuid; k personaos.signing_key_registry%ROWTYPE; x persona_r37c_keys.key_binding%ROWTYPE;
BEGIN
 IF current_user<>'persona_r37c_key_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR octet_length(p_sig) IS DISTINCT FROM 64 THEN RAISE EXCEPTION 'R37C_KEY_STORAGE_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 b:=persona_r37c_keys.decode_body(p_signed,'persona-r37c-key-revocation-v1',18); PERFORM persona_r37c_keys.require_authority(b,n);
 IF jsonb_typeof(b->10) IS DISTINCT FROM 'string' OR (b->>10) !~ '^[0-9a-f]{64}$' OR jsonb_typeof(b->11) IS DISTINCT FROM 'string' OR jsonb_typeof(b->12) IS DISTINCT FROM 'string' OR jsonb_typeof(b->13) IS DISTINCT FROM 'string' OR octet_length(b->>13) NOT BETWEEN 1 AND 256 OR btrim(b->>13)<>b->>13 OR (b->>13) ~ '[[:cntrl:]]' THEN RAISE EXCEPTION 'R37C_KEY_REVOCATION_SHAPE'; END IF;
 binding:=persona_r37c_keys.require_uuid(b->>2); a_id:=persona_r37c_keys.require_uuid(b->>11); op_id:=persona_r37c_keys.require_uuid(b->>12);
 SELECT * INTO STRICT k FROM personaos.signing_key_registry WHERE signing_key_id=b->>3 FOR UPDATE;
 SELECT * INTO STRICT x FROM persona_r37c_keys.key_binding WHERE key_binding_id=binding;
 IF k.is_revoked OR NOT k.is_active OR NOT k.is_enabled OR k.revoked_at IS NOT NULL OR x.signing_key_id IS DISTINCT FROM b->>3 OR x.spki_sha256 IS DISTINCT FROM b->>4 OR x.deployment IS DISTINCT FROM b->>1 OR x.purpose IS DISTINCT FROM b->>5 OR x.role_code IS DISTINCT FROM b->>6 OR x.binding_id IS DISTINCT FROM (b->>7)::uuid OR x.civilization_id IS DISTINCT FROM b->>8 OR x.persona_user_id IS DISTINCT FROM (b->>9)::uuid OR x.enrollment_evidence_sha256 IS DISTINCT FROM b->>10 OR personaos.r37c_registry_fingerprint_v1(k.alg,k.public_key_base64,k.root_signed_pubkey) IS DISTINCT FROM x.spki_sha256 OR EXISTS(SELECT 1 FROM persona_r37c_keys.binding_revocation WHERE key_binding_id=binding) OR EXISTS(SELECT 1 FROM personaos.revocation_list WHERE signing_key_id=x.signing_key_id) THEN RAISE EXCEPTION 'R37C_KEY_REVOCATION_CONTEXT'; END IF;
 IF EXISTS(SELECT 1 FROM persona_r37c_keys.authorization_consumption WHERE authorization_id IN(a_id,op_id) OR management_operation_id IN(a_id,op_id)) THEN RAISE EXCEPTION 'R37C_KEY_AUTHORIZATION_REUSED'; END IF;
 t:=clock_timestamp();
 INSERT INTO persona_r37c_keys.authorization_consumption(authorization_id,management_operation_id,key_binding_id,operation,root_version,root_fingerprint,signed_bytes,signature) VALUES(a_id,op_id,binding,'REVOKE',(b->>14)::bigint,b->>15,p_signed,p_sig);
 INSERT INTO persona_r37c_keys.binding_revocation VALUES(binding,a_id,a_id,t);
 INSERT INTO personaos.revocation_list(revocation_id,kind,pack_id,signing_key_id,reason,revoked_at) VALUES(a_id,'SIGNING_KEY',NULL,x.signing_key_id,'R37C_V4_KEY_REVOKED',t);
 UPDATE personaos.signing_key_registry SET is_enabled=false,is_active=false,is_revoked=true,revoked_reason='R37C_V4_KEY_REVOKED',revoked_at=t WHERE signing_key_id=x.signing_key_id;
 IF NOT FOUND THEN RAISE EXCEPTION 'R37C_KEY_REVOCATION_MISSING'; END IF;
 PERFORM persona_r37c_keys.require_authority(b,floor(extract(epoch FROM clock_timestamp()))::bigint);
 RETURN binding;
END $f$;
REVOKE ALL ON ALL TABLES IN SCHEMA persona_r37c_keys FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA persona_r37c_keys FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
DO $private_acl$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_namespace n CROSS JOIN LATERAL aclexplode(coalesce(n.nspacl,acldefault('n',n.nspowner))) a WHERE n.nspname='persona_r37c_keys' AND a.grantee<>'persona_r37c_key_storage_owner_v1'::regrole)
 OR EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE n.nspname='persona_r37c_keys' AND c.relkind='r' AND a.grantee<>'persona_r37c_key_storage_owner_v1'::regrole)
 OR EXISTS(SELECT 1 FROM pg_proc p JOIN pg_namespace n ON n.oid=p.pronamespace CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE n.nspname='persona_r37c_keys' AND (a.grantee<>'persona_r37c_key_storage_owner_v1'::regrole OR p.prosecdef)) THEN RAISE EXCEPTION 'R37C_PRIVATE_ACL_DRIFT'; END IF;
END $private_acl$;
CREATE TRIGGER r37c_registry_serialize_v1 BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON personaos.signing_key_registry FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_keys.serialize_registry_write();
CREATE TRIGGER r37c_registry_guard_v1 BEFORE INSERT OR UPDATE OR DELETE ON personaos.signing_key_registry FOR EACH ROW EXECUTE FUNCTION persona_r37c_keys.guard_registry_row();
CREATE TRIGGER r37c_revocation_serialize_v1 BEFORE INSERT OR UPDATE OR DELETE OR TRUNCATE ON personaos.revocation_list FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_keys.serialize_registry_write();
CREATE TRIGGER r37c_revocation_guard_v1 BEFORE INSERT OR UPDATE OR DELETE ON personaos.revocation_list FOR EACH ROW EXECUTE FUNCTION persona_r37c_keys.guard_revocation_row();
-- Change only the observed legacy body, preserving all other pg_proc attributes and grants.
DO $legacy$
DECLARE oid_old oid:=to_regprocedure('personaos.register_signing_key(text,text,text,boolean)'); d text; changed text; prior jsonb; after_meta jsonb;
BEGIN
 SELECT to_jsonb(p)-'prosrc',pg_get_functiondef(p.oid) INTO STRICT prior,d FROM pg_proc p WHERE p.oid=oid_old;
 changed:=replace(d,E'\nBEGIN\n\n  INSERT INTO personaos.signing_key_registry(',E'\nBEGIN\n  IF pg_catalog.left(p_signing_key_id,8)=''r37c-v4:'' THEN RAISE EXCEPTION ''R37C_V4_LEGACY_REGISTRATION_DENIED'' USING ERRCODE=''42501''; END IF;\n  PERFORM pg_catalog.pg_advisory_xact_lock(12400421002::bigint);\n\n  INSERT INTO personaos.signing_key_registry(');
 IF changed=d THEN RAISE EXCEPTION 'R37C_LEGACY_PATCH_ANCHOR'; END IF;
 d:=changed; changed:=replace(d,'WHERE signing_key_id <> p_signing_key_id;','WHERE signing_key_id <> p_signing_key_id AND pg_catalog.left(signing_key_id,8) <> ''r37c-v4:'';');
 IF changed=d THEN RAISE EXCEPTION 'R37C_LEGACY_PATCH_SCOPE'; END IF;
 EXECUTE changed;
 SELECT to_jsonb(p)-'prosrc' INTO STRICT after_meta FROM pg_proc p WHERE p.oid=oid_old;
 IF after_meta IS DISTINCT FROM prior THEN RAISE EXCEPTION 'R37C_LEGACY_FUNCTION_METADATA_DRIFT'; END IF;
END $legacy$;
COMMIT;
