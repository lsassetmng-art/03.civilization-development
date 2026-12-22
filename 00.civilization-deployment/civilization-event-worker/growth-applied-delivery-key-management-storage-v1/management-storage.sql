-- R37C private append-only management evidence. Owner-only; no runtime LOGIN or membership.
-- Ed25519 and independently protected current pin/fence are verified outside this SQL.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='25s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('transaction_isolation')<>'read committed' OR current_setting('personaos.r37c_management_storage_install_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND (rolsuper OR rolbypassrls)) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_INSTALL_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='persona_r37c_management_owner_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('persona_r37c_management_owner_v1') OR roleid=to_regrole('persona_r37c_management_owner_v1')) OR to_regnamespace('persona_r37c_management') IS NOT NULL THEN RAISE EXCEPTION 'R37C_MANAGEMENT_OWNER_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 LOCK TABLE persona_r37c_keys.authorization_consumption IN ACCESS EXCLUSIVE MODE;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='persona_r37c_keys.authorization_consumption'::regclass AND relowner='persona_r37c_key_storage_owner_v1'::regrole AND relrowsecurity AND relforcerowsecurity AND relkind='r') OR NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='persona_r37c_keys.authorization_consumption'::regclass AND contype='u' AND convalidated AND pg_get_constraintdef(oid)='UNIQUE (management_operation_id)') OR EXISTS(SELECT 1 FROM pg_policy WHERE polrelid='persona_r37c_keys.authorization_consumption'::regclass AND polname='r37c_management_consumption_read_v1') THEN RAISE EXCEPTION 'R37C_MANAGEMENT_BASELINE_DENIED'; END IF;
END $gate$;
CREATE SCHEMA persona_r37c_management AUTHORIZATION persona_r37c_management_owner_v1;
REVOKE ALL ON SCHEMA persona_r37c_management FROM PUBLIC,anon,authenticated,service_role;
-- Read only the existing single-consumption ID, not the signed bodies or key evidence.
GRANT USAGE ON SCHEMA persona_r37c_keys TO persona_r37c_management_owner_v1;
GRANT SELECT(management_operation_id) ON persona_r37c_keys.authorization_consumption TO persona_r37c_management_owner_v1;
CREATE POLICY r37c_management_consumption_read_v1 ON persona_r37c_keys.authorization_consumption FOR SELECT TO persona_r37c_management_owner_v1 USING(true);
-- Only the public binding coordinates and revocation marker needed by the management issuer.
GRANT SELECT(key_binding_id,signing_key_id,spki_sha256,deployment,purpose,role_code,binding_id,civilization_id,persona_user_id,enrollment_evidence_sha256,valid_from_epoch,valid_until_epoch) ON persona_r37c_keys.key_binding TO persona_r37c_management_owner_v1;
GRANT SELECT(key_binding_id) ON persona_r37c_keys.binding_revocation TO persona_r37c_management_owner_v1;
CREATE POLICY r37c_management_binding_read_v1 ON persona_r37c_keys.key_binding FOR SELECT TO persona_r37c_management_owner_v1 USING(true);
CREATE POLICY r37c_management_binding_read_v1 ON persona_r37c_keys.binding_revocation FOR SELECT TO persona_r37c_management_owner_v1 USING(true);
SET LOCAL ROLE persona_r37c_management_owner_v1;
CREATE TABLE persona_r37c_management.management_evidence (
 approval_id uuid PRIMARY KEY,
 kind text NOT NULL CHECK(kind IN ('root_initialize','root_rotate','root_retire','grant_issue','grant_revoke','operation_issue','operation_cancel')),
 deployment text NOT NULL CHECK(deployment ~ '^[A-Za-z0-9._:-]{1,128}$'),
 approval_set_id uuid NOT NULL, approval_set_version bigint NOT NULL CHECK(approval_set_version BETWEEN 1 AND 9007199254740991),
 manifest_sha256 text NOT NULL CHECK(manifest_sha256 ~ '^[0-9a-f]{64}$'),
 body jsonb NOT NULL CHECK(jsonb_typeof(body)='object'),
 signed_bytes bytea NOT NULL CHECK(octet_length(signed_bytes) BETWEEN 1 AND 16384),
 signature_a bytea NOT NULL CHECK(octet_length(signature_a)=64), signature_b bytea NOT NULL CHECK(octet_length(signature_b)=64 AND signature_b<>signature_a),
 evidence_sha256 text GENERATED ALWAYS AS (encode(sha256(decode('706572736f6e612d723337632d6d616e6167656d656e742d65766964656e63652d763100','hex')||signed_bytes||signature_a||signature_b),'hex')) STORED UNIQUE,
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK(body->>'approval_id' IS NOT DISTINCT FROM approval_id::text), CHECK(body->>'deployment' IS NOT DISTINCT FROM deployment),
 CHECK(body->>'approval_set_id' IS NOT DISTINCT FROM approval_set_id::text), CHECK(body->>'approval_set_version' IS NOT DISTINCT FROM approval_set_version::text)
);
CREATE UNIQUE INDEX root_revision_uq ON persona_r37c_management.management_evidence(deployment,((body->>'root_version')::bigint)) WHERE kind IN ('root_initialize','root_rotate');
CREATE UNIQUE INDEX root_fingerprint_uq ON persona_r37c_management.management_evidence((body->>'root_fingerprint')) WHERE kind IN ('root_initialize','root_rotate');
CREATE UNIQUE INDEX root_retire_uq ON persona_r37c_management.management_evidence(deployment,((body->>'root_version')::bigint)) WHERE kind='root_retire';
CREATE UNIQUE INDEX grant_issue_uq ON persona_r37c_management.management_evidence((body->>'grant_id')) WHERE kind='grant_issue';
CREATE UNIQUE INDEX grant_revoke_uq ON persona_r37c_management.management_evidence((body->>'grant_id')) WHERE kind='grant_revoke';
CREATE UNIQUE INDEX operation_issue_uq ON persona_r37c_management.management_evidence((body->>'operation_ref')) WHERE kind='operation_issue';
CREATE UNIQUE INDEX operation_cancel_uq ON persona_r37c_management.management_evidence((body->>'operation_ref')) WHERE kind='operation_cancel';
ALTER TABLE persona_r37c_management.management_evidence ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_management.management_evidence FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_read ON persona_r37c_management.management_evidence FOR SELECT TO persona_r37c_management_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_r37c_management.management_evidence FOR INSERT TO persona_r37c_management_owner_v1 WITH CHECK(true);
REVOKE ALL ON persona_r37c_management.management_evidence FROM PUBLIC,anon,authenticated,service_role;
-- One physical evidence truth; six purpose-specific read projections, no independent mutable state.
CREATE VIEW persona_r37c_management.root_revision WITH (security_invoker=true) AS SELECT * FROM persona_r37c_management.management_evidence WHERE kind IN ('root_initialize','root_rotate');
CREATE VIEW persona_r37c_management.root_retirement WITH (security_invoker=true) AS SELECT * FROM persona_r37c_management.management_evidence WHERE kind='root_retire';
CREATE VIEW persona_r37c_management.manager_grant WITH (security_invoker=true) AS SELECT * FROM persona_r37c_management.management_evidence WHERE kind='grant_issue';
CREATE VIEW persona_r37c_management.manager_grant_revocation WITH (security_invoker=true) AS SELECT * FROM persona_r37c_management.management_evidence WHERE kind='grant_revoke';
CREATE VIEW persona_r37c_management.management_operation WITH (security_invoker=true) AS SELECT * FROM persona_r37c_management.management_evidence WHERE kind='operation_issue';
CREATE VIEW persona_r37c_management.operation_cancellation WITH (security_invoker=true) AS SELECT * FROM persona_r37c_management.management_evidence WHERE kind='operation_cancel';
CREATE FUNCTION persona_r37c_management.reject_mutation_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$ BEGIN RAISE EXCEPTION 'R37C_MANAGEMENT_IMMUTABLE' USING ERRCODE='42501'; END $f$;
CREATE TRIGGER immutable_statement BEFORE UPDATE OR DELETE OR TRUNCATE ON persona_r37c_management.management_evidence FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_management.reject_mutation_v1();
CREATE FUNCTION persona_r37c_management.lock_v1() RETURNS void LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$ BEGIN
 IF current_user<>'persona_r37c_management_owner_v1' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R37C_MANAGEMENT_OWNER_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
END $f$;
-- Acquire lifecycle lock before any row mutation (including direct owner INSERT).
CREATE FUNCTION persona_r37c_management.lock_insert_v1() RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$ BEGIN PERFORM persona_r37c_management.lock_v1(); RETURN NULL; END $f$;
CREATE TRIGGER lock_insert BEFORE INSERT ON persona_r37c_management.management_evidence FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_management.lock_insert_v1();
CREATE FUNCTION persona_r37c_management.vector_v1(k text,b jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
BEGIN
 CASE k
 WHEN 'root_initialize' THEN
  IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(b))<>12 OR NOT (b ?& ARRAY['version','deployment','approval_id','approval_set_id','approval_set_version','approval_set_sha256','issued_at','expires_at','root_version','root_fingerprint','public_key_base64','purpose']) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_BODY_DENIED'; END IF;
  RETURN jsonb_build_array(b->'version',b->'deployment',b->'approval_id',b->'approval_set_id',b->'approval_set_version',b->'approval_set_sha256',b->'issued_at',b->'expires_at',b->'root_version',b->'root_fingerprint',b->'public_key_base64',b->'purpose');
 WHEN 'root_rotate' THEN
  IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(b))<>15 OR NOT (b ?& ARRAY['version','deployment','approval_id','approval_set_id','approval_set_version','approval_set_sha256','issued_at','expires_at','root_version','root_fingerprint','public_key_base64','purpose','prior_root_version','prior_root_fingerprint','prior_root_evidence_sha256']) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_BODY_DENIED'; END IF;
  RETURN jsonb_build_array(b->'version',b->'deployment',b->'approval_id',b->'approval_set_id',b->'approval_set_version',b->'approval_set_sha256',b->'issued_at',b->'expires_at',b->'root_version',b->'root_fingerprint',b->'public_key_base64',b->'purpose',b->'prior_root_version',b->'prior_root_fingerprint',b->'prior_root_evidence_sha256');
 WHEN 'root_retire' THEN
  IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(b))<>12 OR NOT (b ?& ARRAY['version','deployment','approval_id','approval_set_id','approval_set_version','approval_set_sha256','issued_at','expires_at','root_version','root_fingerprint','root_evidence_sha256','reason']) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_BODY_DENIED'; END IF;
  RETURN jsonb_build_array(b->'version',b->'deployment',b->'approval_id',b->'approval_set_id',b->'approval_set_version',b->'approval_set_sha256',b->'issued_at',b->'expires_at',b->'root_version',b->'root_fingerprint',b->'root_evidence_sha256',b->'reason');
 WHEN 'grant_issue' THEN
  IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(b))<>15 OR NOT (b ?& ARRAY['version','deployment','approval_id','approval_set_id','approval_set_version','approval_set_sha256','issued_at','expires_at','grant_id','binding_id','civilization_id','persona_user_id','scope','valid_from_epoch','valid_until_epoch']) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_BODY_DENIED'; END IF;
  RETURN jsonb_build_array(b->'version',b->'deployment',b->'approval_id',b->'approval_set_id',b->'approval_set_version',b->'approval_set_sha256',b->'issued_at',b->'expires_at',b->'grant_id',b->'binding_id',b->'civilization_id',b->'persona_user_id',b->'scope',b->'valid_from_epoch',b->'valid_until_epoch');
 WHEN 'grant_revoke' THEN
  IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(b))<>14 OR NOT (b ?& ARRAY['version','deployment','approval_id','approval_set_id','approval_set_version','approval_set_sha256','issued_at','expires_at','grant_id','binding_id','civilization_id','persona_user_id','grant_evidence_sha256','reason']) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_BODY_DENIED'; END IF;
  RETURN jsonb_build_array(b->'version',b->'deployment',b->'approval_id',b->'approval_set_id',b->'approval_set_version',b->'approval_set_sha256',b->'issued_at',b->'expires_at',b->'grant_id',b->'binding_id',b->'civilization_id',b->'persona_user_id',b->'grant_evidence_sha256',b->'reason');
 WHEN 'operation_issue' THEN
  IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(b))<>17 OR NOT (b ?& ARRAY['version','deployment','approval_id','approval_set_id','approval_set_version','approval_set_sha256','issued_at','expires_at','operation_ref','kind','expected','manager','grant_evidence_sha256','root_version','root_fingerprint','valid_from_epoch','valid_until_epoch']) OR jsonb_typeof((b->'manager')) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys((b->'manager')))<>6 OR NOT ((b->'manager') ?& ARRAY['binding_id','civilization_id','persona_user_id','civilization_session_id','persona_session_id','grant_id']) OR (CASE b->>'kind' WHEN 'enroll' THEN jsonb_typeof((b->'expected')) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys((b->'expected')))<>13 OR NOT ((b->'expected') ?& ARRAY['deployment','key_binding_id','signing_key_id','spki_sha256','purpose','role_code','binding_id','civilization_id','persona_user_id','valid_from_epoch','valid_until_epoch','enrollment_id','management_operation_id']) WHEN 'revoke' THEN jsonb_typeof((b->'expected')) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys((b->'expected')))<>13 OR NOT ((b->'expected') ?& ARRAY['deployment','key_binding_id','signing_key_id','spki_sha256','purpose','role_code','binding_id','civilization_id','persona_user_id','enrollment_evidence_sha256','revocation_id','management_operation_id','reason']) ELSE true END) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_BODY_DENIED'; END IF;
  RETURN jsonb_build_array(b->'version',b->'deployment',b->'approval_id',b->'approval_set_id',b->'approval_set_version',b->'approval_set_sha256',b->'issued_at',b->'expires_at',b->'operation_ref',b->'kind',(CASE b->>'kind' WHEN 'enroll' THEN jsonb_build_array((b->'expected')->'deployment',(b->'expected')->'key_binding_id',(b->'expected')->'signing_key_id',(b->'expected')->'spki_sha256',(b->'expected')->'purpose',(b->'expected')->'role_code',(b->'expected')->'binding_id',(b->'expected')->'civilization_id',(b->'expected')->'persona_user_id',(b->'expected')->'valid_from_epoch',(b->'expected')->'valid_until_epoch',(b->'expected')->'enrollment_id',(b->'expected')->'management_operation_id') ELSE jsonb_build_array((b->'expected')->'deployment',(b->'expected')->'key_binding_id',(b->'expected')->'signing_key_id',(b->'expected')->'spki_sha256',(b->'expected')->'purpose',(b->'expected')->'role_code',(b->'expected')->'binding_id',(b->'expected')->'civilization_id',(b->'expected')->'persona_user_id',(b->'expected')->'enrollment_evidence_sha256',(b->'expected')->'revocation_id',(b->'expected')->'management_operation_id',(b->'expected')->'reason') END),jsonb_build_array((b->'manager')->'binding_id',(b->'manager')->'civilization_id',(b->'manager')->'persona_user_id',(b->'manager')->'civilization_session_id',(b->'manager')->'persona_session_id',(b->'manager')->'grant_id'),b->'grant_evidence_sha256',b->'root_version',b->'root_fingerprint',b->'valid_from_epoch',b->'valid_until_epoch');
 WHEN 'operation_cancel' THEN
  IF jsonb_typeof(b) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(b))<>14 OR NOT (b ?& ARRAY['version','deployment','approval_id','approval_set_id','approval_set_version','approval_set_sha256','issued_at','expires_at','operation_ref','kind','operation_evidence_sha256','manager','subject','reason']) OR jsonb_typeof((b->'manager')) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys((b->'manager')))<>6 OR NOT ((b->'manager') ?& ARRAY['binding_id','civilization_id','persona_user_id','civilization_session_id','persona_session_id','grant_id']) OR jsonb_typeof((b->'subject')) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys((b->'subject')))<>3 OR NOT ((b->'subject') ?& ARRAY['binding_id','civilization_id','persona_user_id']) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_BODY_DENIED'; END IF;
  RETURN jsonb_build_array(b->'version',b->'deployment',b->'approval_id',b->'approval_set_id',b->'approval_set_version',b->'approval_set_sha256',b->'issued_at',b->'expires_at',b->'operation_ref',b->'kind',b->'operation_evidence_sha256',jsonb_build_array((b->'manager')->'binding_id',(b->'manager')->'civilization_id',(b->'manager')->'persona_user_id',(b->'manager')->'civilization_session_id',(b->'manager')->'persona_session_id',(b->'manager')->'grant_id'),jsonb_build_array((b->'subject')->'binding_id',(b->'subject')->'civilization_id',(b->'subject')->'persona_user_id'),b->'reason');
 ELSE RAISE EXCEPTION 'R37C_MANAGEMENT_BODY_DENIED';
 END CASE;
END $f$;
CREATE FUNCTION persona_r37c_management.guard_insert_v1() RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE b jsonb:=NEW.body; root persona_r37c_management.management_evidence%ROWTYPE; g persona_r37c_management.management_evidence%ROWTYPE; o persona_r37c_management.management_evidence%ROWTYPE; prior persona_r37c_management.management_evidence%ROWTYPE; domain bytea; t bigint; rv bigint; gid text; op text;
BEGIN
 PERFORM persona_r37c_management.lock_v1();
 t:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF b->>'version' IS DISTINCT FROM 'persona-r37c-management-'||replace(NEW.kind,'_','-')||'-v1' OR jsonb_typeof(b->'issued_at') IS DISTINCT FROM 'number' OR jsonb_typeof(b->'expires_at') IS DISTINCT FROM 'number' OR (b->>'issued_at')::bigint<=0 OR (b->>'issued_at')::bigint>t OR (b->>'expires_at')::bigint<=t OR (b->>'expires_at')::bigint-(b->>'issued_at')::bigint>120 OR coalesce(b->>'approval_set_sha256','') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37C_MANAGEMENT_TIME_OR_BODY_DENIED' USING ERRCODE='42501'; END IF;
 domain:=convert_to(b->>'version','UTF8')||decode('00','hex');
 IF substring(NEW.signed_bytes FROM 1 FOR octet_length(domain)) IS DISTINCT FROM domain OR convert_from(substring(NEW.signed_bytes FROM octet_length(domain)+1),'UTF8')::jsonb IS DISTINCT FROM persona_r37c_management.vector_v1(NEW.kind,b) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_BYTES_DENIED' USING ERRCODE='42501'; END IF;
 -- This is an observed-evidence high water, NOT the independent protected pin authority.
 SELECT * INTO prior FROM persona_r37c_management.management_evidence WHERE deployment=NEW.deployment ORDER BY approval_set_version DESC,recorded_at DESC,approval_id DESC LIMIT 1;
 IF FOUND AND (NEW.approval_set_id<>prior.approval_set_id OR NEW.approval_set_version<prior.approval_set_version OR (NEW.approval_set_version=prior.approval_set_version AND (NEW.manifest_sha256<>prior.manifest_sha256 OR b->>'approval_set_sha256' IS DISTINCT FROM prior.body->>'approval_set_sha256'))) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_PIN_DRIFT' USING ERRCODE='42501'; END IF;
 SELECT * INTO root FROM persona_r37c_management.root_revision WHERE deployment=NEW.deployment ORDER BY (body->>'root_version')::bigint DESC LIMIT 1;
 IF NEW.kind IN ('root_initialize','root_rotate','root_retire') THEN
  rv:=(b->>'root_version')::bigint;
  IF rv IS NULL OR rv<1 OR rv>9007199254740991 OR coalesce(b->>'root_fingerprint','') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ROOT_DENIED' USING ERRCODE='42501'; END IF;
  IF NEW.kind IN ('root_initialize','root_rotate') THEN
   IF b->>'purpose' IS DISTINCT FROM 'r37c_key_enrollment_authority' OR octet_length(decode(b->>'public_key_base64','base64')) IS DISTINCT FROM 44 OR encode(decode(b->>'public_key_base64','base64'),'base64') IS DISTINCT FROM b->>'public_key_base64' OR substring(decode(b->>'public_key_base64','base64') FROM 1 FOR 12) IS DISTINCT FROM decode('302a300506032b6570032100','hex') OR encode(sha256(decode(b->>'public_key_base64','base64')),'hex') IS DISTINCT FROM b->>'root_fingerprint' THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ROOT_DENIED' USING ERRCODE='42501'; END IF;
  END IF;
  IF NEW.kind='root_initialize' THEN
   IF root.approval_id IS NOT NULL OR rv<>1 THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ROOT_PREDECESSOR' USING ERRCODE='42501'; END IF;
  ELSIF NEW.kind='root_rotate' THEN
   IF root.approval_id IS NULL OR rv IS DISTINCT FROM (root.body->>'root_version')::bigint+1 OR b->>'prior_root_version' IS DISTINCT FROM root.body->>'root_version' OR b->>'prior_root_fingerprint' IS DISTINCT FROM root.body->>'root_fingerprint' OR b->>'prior_root_evidence_sha256' IS DISTINCT FROM root.evidence_sha256 OR b->>'root_fingerprint'=root.body->>'root_fingerprint' THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ROOT_PREDECESSOR' USING ERRCODE='42501'; END IF;
  ELSE
   IF root.approval_id IS NULL OR b->>'root_version' IS DISTINCT FROM root.body->>'root_version' OR b->>'root_fingerprint' IS DISTINCT FROM root.body->>'root_fingerprint' OR b->>'root_evidence_sha256' IS DISTINCT FROM root.evidence_sha256 OR EXISTS(SELECT 1 FROM persona_r37c_management.root_retirement r WHERE r.deployment=NEW.deployment AND r.body->>'root_version'=b->>'root_version') THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ROOT_PREDECESSOR' USING ERRCODE='42501'; END IF;
  END IF;
 ELSIF NEW.kind IN ('grant_issue','grant_revoke') THEN
  gid:=b->>'grant_id';
  IF gid IS NULL OR gid::uuid::text<>gid OR gid='00000000-0000-0000-0000-000000000000' OR b->>'binding_id' IS NULL OR b->>'persona_user_id' IS NULL OR b->>'civilization_id' IS NULL THEN RAISE EXCEPTION 'R37C_MANAGEMENT_GRANT_DENIED' USING ERRCODE='42501'; END IF;
  IF NEW.kind='grant_issue' THEN
   IF coalesce(b->>'scope','') NOT IN ('enroll','revoke','enroll_revoke') OR (b->>'valid_from_epoch')::bigint IS NULL OR (b->>'valid_until_epoch')::bigint IS NULL OR (b->>'valid_from_epoch')::bigint>t OR (b->>'valid_until_epoch')::bigint<=t OR EXISTS(SELECT 1 FROM persona_r37c_management.manager_grant x WHERE x.deployment=NEW.deployment AND ((x.body->>'binding_id'=b->>'binding_id') OR (x.body->>'civilization_id'=b->>'civilization_id') OR (x.body->>'persona_user_id'=b->>'persona_user_id')) AND (x.body->>'valid_until_epoch')::bigint>t AND NOT EXISTS(SELECT 1 FROM persona_r37c_management.manager_grant_revocation y WHERE y.body->>'grant_id'=x.body->>'grant_id')) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_GRANT_DENIED' USING ERRCODE='42501'; END IF;
  ELSE
   SELECT * INTO g FROM persona_r37c_management.manager_grant WHERE deployment=NEW.deployment AND body->>'grant_id'=gid;
   IF g.approval_id IS NULL OR b->>'grant_evidence_sha256' IS DISTINCT FROM g.evidence_sha256 OR (b->>'binding_id',b->>'civilization_id',b->>'persona_user_id') IS DISTINCT FROM (g.body->>'binding_id',g.body->>'civilization_id',g.body->>'persona_user_id') OR EXISTS(SELECT 1 FROM persona_r37c_management.manager_grant_revocation WHERE body->>'grant_id'=gid) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_GRANT_DENIED' USING ERRCODE='42501'; END IF;
  END IF;
 ELSE
  op:=b->>'operation_ref'; gid:=b->'manager'->>'grant_id';
  IF op IS NULL OR op::uuid::text<>op OR coalesce(b->>'kind','') NOT IN ('enroll','revoke') OR EXISTS(SELECT 1 FROM persona_r37c_keys.authorization_consumption ac WHERE ac.management_operation_id=op::uuid) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_OPERATION_DENIED' USING ERRCODE='42501'; END IF;
  IF NEW.kind='operation_issue' THEN
   SELECT * INTO g FROM persona_r37c_management.manager_grant WHERE deployment=NEW.deployment AND body->>'grant_id'=gid;
   IF root.approval_id IS NULL OR root.manifest_sha256<>NEW.manifest_sha256 OR b->>'root_version' IS DISTINCT FROM root.body->>'root_version' OR b->>'root_fingerprint' IS DISTINCT FROM root.body->>'root_fingerprint' OR EXISTS(SELECT 1 FROM persona_r37c_management.root_retirement r WHERE r.deployment=NEW.deployment AND r.body->>'root_version'=root.body->>'root_version') THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ROOT_DENIED' USING ERRCODE='42501'; END IF;
   IF g.approval_id IS NULL OR g.manifest_sha256<>NEW.manifest_sha256 OR b->>'grant_evidence_sha256' IS DISTINCT FROM g.evidence_sha256 OR (b->'manager'->>'binding_id',b->'manager'->>'civilization_id',b->'manager'->>'persona_user_id') IS DISTINCT FROM (g.body->>'binding_id',g.body->>'civilization_id',g.body->>'persona_user_id') OR (g.body->>'valid_from_epoch')::bigint>t OR (g.body->>'valid_until_epoch')::bigint<=t OR g.body->>'scope' NOT IN (b->>'kind','enroll_revoke') OR EXISTS(SELECT 1 FROM persona_r37c_management.manager_grant_revocation WHERE body->>'grant_id'=gid) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_GRANT_DENIED' USING ERRCODE='42501'; END IF;
   IF b->'expected'->>'deployment' IS DISTINCT FROM NEW.deployment OR b->'expected'->>'management_operation_id' IS DISTINCT FROM op OR (b->>'valid_from_epoch')::bigint IS NULL OR (b->>'valid_until_epoch')::bigint IS NULL OR (b->>'valid_from_epoch')::bigint>t OR (b->>'valid_until_epoch')::bigint<=t OR (b->>'valid_until_epoch')::bigint>(g.body->>'valid_until_epoch')::bigint THEN RAISE EXCEPTION 'R37C_MANAGEMENT_OPERATION_DENIED' USING ERRCODE='42501'; END IF;
   IF b->>'kind'='revoke' AND NOT EXISTS(SELECT 1 FROM persona_r37c_keys.key_binding x WHERE (x.key_binding_id::text,x.signing_key_id,x.spki_sha256,x.deployment,x.purpose,x.role_code,x.binding_id::text,x.civilization_id,x.persona_user_id::text,x.enrollment_evidence_sha256)=(b->'expected'->>'key_binding_id',b->'expected'->>'signing_key_id',b->'expected'->>'spki_sha256',b->'expected'->>'deployment',b->'expected'->>'purpose',b->'expected'->>'role_code',b->'expected'->>'binding_id',b->'expected'->>'civilization_id',b->'expected'->>'persona_user_id',b->'expected'->>'enrollment_evidence_sha256') AND NOT EXISTS(SELECT 1 FROM persona_r37c_keys.binding_revocation r WHERE r.key_binding_id=x.key_binding_id)) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_REVOKE_TARGET_DENIED' USING ERRCODE='42501'; END IF;
   IF b->>'kind'='enroll' AND EXISTS(SELECT 1 FROM persona_r37c_keys.key_binding x WHERE x.key_binding_id=(b->'expected'->>'key_binding_id')::uuid OR x.signing_key_id=b->'expected'->>'signing_key_id' OR x.spki_sha256=b->'expected'->>'spki_sha256') THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ENROLL_TARGET_DENIED' USING ERRCODE='42501'; END IF;
  ELSE
   SELECT * INTO o FROM persona_r37c_management.management_operation WHERE deployment=NEW.deployment AND body->>'operation_ref'=op;
   IF o.approval_id IS NULL OR b->>'operation_evidence_sha256' IS DISTINCT FROM o.evidence_sha256 OR b->>'kind' IS DISTINCT FROM o.body->>'kind' OR b->'manager' IS DISTINCT FROM o.body->'manager' OR b->'subject' IS DISTINCT FROM jsonb_build_object('binding_id',o.body->'expected'->'binding_id','civilization_id',o.body->'expected'->'civilization_id','persona_user_id',o.body->'expected'->'persona_user_id') OR EXISTS(SELECT 1 FROM persona_r37c_management.operation_cancellation WHERE body->>'operation_ref'=op) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_OPERATION_DENIED' USING ERRCODE='42501'; END IF;
  END IF;
 END IF;
 NEW.recorded_at:=clock_timestamp(); RETURN NEW;
END $f$;
CREATE TRIGGER guard_insert BEFORE INSERT ON persona_r37c_management.management_evidence FOR EACH ROW EXECUTE FUNCTION persona_r37c_management.guard_insert_v1();
CREATE FUNCTION persona_r37c_management.store_verified_v1(k text,b jsonb,raw bytea,a bytea,z bytea,manifest text) RETURNS text LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE digest text; BEGIN
 PERFORM persona_r37c_management.lock_v1();
 INSERT INTO persona_r37c_management.management_evidence(approval_id,kind,deployment,approval_set_id,approval_set_version,manifest_sha256,body,signed_bytes,signature_a,signature_b) VALUES((b->>'approval_id')::uuid,k,b->>'deployment',(b->>'approval_set_id')::uuid,(b->>'approval_set_version')::bigint,manifest,b,raw,a,z) RETURNING evidence_sha256 INTO digest;
 RETURN digest;
END $f$;
CREATE FUNCTION persona_r37c_management.read_evidence_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE r jsonb; BEGIN
 PERFORM persona_r37c_management.lock_v1();
 SELECT jsonb_build_object('body',body,'canonical_bytes_hex',encode(signed_bytes,'hex'),'signature_a_hex',encode(signature_a,'hex'),'signature_b_hex',encode(signature_b,'hex'),'manifest_sha256',manifest_sha256,'evidence_sha256',evidence_sha256) INTO STRICT r FROM persona_r37c_management.management_evidence WHERE approval_id=id;
 RETURN r;
END $f$;
-- DB-clock freshness immediately before the outer trusted commit. No commit capability here.
CREATE FUNCTION persona_r37c_management.assert_ready_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE e persona_r37c_management.management_evidence%ROWTYPE; BEGIN
 PERFORM persona_r37c_management.lock_v1();
 SELECT * INTO STRICT e FROM persona_r37c_management.management_evidence WHERE approval_id=id;
 IF (e.body->>'expires_at')::bigint<=extract(epoch FROM clock_timestamp()) OR (e.kind IN ('grant_issue','operation_issue') AND (e.body->>'valid_until_epoch')::bigint<=extract(epoch FROM clock_timestamp())) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_EXPIRED' USING ERRCODE='42501'; END IF;
 RETURN persona_r37c_management.read_evidence_v1(id);
END $f$;
-- Pending-operation owner read. It does not establish a live MFA/subject binding or a protected external pin.
-- A consumed operation cannot be read as pending. Post-write same-TX consumption read is a separate port.
CREATE FUNCTION persona_r37c_management.read_current_root_v1(dep text,manifest text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE r persona_r37c_management.management_evidence%ROWTYPE; seen persona_r37c_management.management_evidence%ROWTYPE; BEGIN
 PERFORM persona_r37c_management.lock_v1();
 IF coalesce(dep,'') !~ '^[A-Za-z0-9._:-]{1,128} FROM PUBLIC,anon,authenticated,service_role;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.relnamespace='persona_r37c_management'::regnamespace AND c.relkind IN ('r','v') AND a.grantee<>c.relowner) OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.pronamespace='persona_r37c_management'::regnamespace AND (a.grantee<>p.proowner OR p.prosecdef)) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
 OR coalesce(manifest,'') !~ '^[0-9a-f]{64} FROM PUBLIC,anon,authenticated,service_role;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.relnamespace='persona_r37c_management'::regnamespace AND c.relkind IN ('r','v') AND a.grantee<>c.relowner) OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.pronamespace='persona_r37c_management'::regnamespace AND (a.grantee<>p.proowner OR p.prosecdef)) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
 THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ROOT_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO r FROM persona_r37c_management.root_revision WHERE deployment=dep ORDER BY (body->>'root_version')::bigint DESC LIMIT 1;
 SELECT * INTO seen FROM persona_r37c_management.management_evidence WHERE deployment=dep ORDER BY approval_set_version DESC,recorded_at DESC,approval_id DESC LIMIT 1;
 IF r.approval_id IS NULL OR seen.approval_id IS NULL OR r.manifest_sha256<>manifest OR seen.manifest_sha256<>manifest OR EXISTS(SELECT 1 FROM persona_r37c_management.root_retirement x WHERE x.deployment=dep AND x.body->>'root_version'=r.body->>'root_version') THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ROOT_DENIED' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('deployment',r.deployment,'root_version',r.body->'root_version','root_fingerprint',r.body->'root_fingerprint','public_key_base64',r.body->'public_key_base64','active',true);
END $f$;
CREATE FUNCTION persona_r37c_management.read_pending_operation_v1(ref uuid,dep text,manifest text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE o persona_r37c_management.management_evidence%ROWTYPE; g persona_r37c_management.management_evidence%ROWTYPE; r jsonb; t bigint; BEGIN
 PERFORM persona_r37c_management.lock_v1();
 t:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 SELECT * INTO o FROM persona_r37c_management.management_operation WHERE deployment=dep AND body->>'operation_ref'=ref::text;
 IF o.approval_id IS NULL OR o.manifest_sha256 IS DISTINCT FROM manifest OR (o.body->>'valid_from_epoch')::bigint>t OR (o.body->>'valid_until_epoch')::bigint<=t OR EXISTS(SELECT 1 FROM persona_r37c_management.operation_cancellation x WHERE x.body->>'operation_ref'=ref::text) OR EXISTS(SELECT 1 FROM persona_r37c_keys.authorization_consumption c WHERE c.management_operation_id=ref) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_OPERATION_DENIED' USING ERRCODE='42501'; END IF;
 r:=persona_r37c_management.read_current_root_v1(dep,manifest);
 IF r->'root_version' IS DISTINCT FROM o.body->'root_version' OR r->'root_fingerprint' IS DISTINCT FROM o.body->'root_fingerprint' THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ROOT_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO g FROM persona_r37c_management.manager_grant WHERE deployment=dep AND body->>'grant_id'=o.body->'manager'->>'grant_id';
 IF g.approval_id IS NULL OR g.manifest_sha256 IS DISTINCT FROM manifest OR g.evidence_sha256 IS DISTINCT FROM o.body->>'grant_evidence_sha256' OR (g.body->>'valid_from_epoch')::bigint>t OR (g.body->>'valid_until_epoch')::bigint<=t OR g.body->>'scope' NOT IN (o.body->>'kind','enroll_revoke') OR EXISTS(SELECT 1 FROM persona_r37c_management.manager_grant_revocation x WHERE x.body->>'grant_id'=g.body->>'grant_id') THEN RAISE EXCEPTION 'R37C_MANAGEMENT_GRANT_DENIED' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('operation_ref',o.body->'operation_ref','kind',o.body->'kind','expected',o.body->'expected','manager',o.body->'manager');
END $f$;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA persona_r37c_management FROM PUBLIC,anon,authenticated,service_role;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.relnamespace='persona_r37c_management'::regnamespace AND c.relkind IN ('r','v') AND a.grantee<>c.relowner) OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.pronamespace='persona_r37c_management'::regnamespace AND (a.grantee<>p.proowner OR p.prosecdef)) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
