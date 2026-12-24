-- R37C A: protected admission state. No login, IAM assignment, real pin or secret provisioning.
-- Installed only after the exact R3 baseline; the same advisory xact lock fences changes and writes.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='25s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('personaos.r37c_a_install_approved',true) IS DISTINCT FROM 'yes' OR current_setting('transaction_isolation')<>'read committed' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_A_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 IF to_regnamespace('persona_r37c_control') IS NOT NULL OR to_regrole('r37c_a_control_owner_v1') IS NOT NULL OR to_regrole('r37c_a_control_writer_v1') IS NOT NULL OR to_regrole('r37c_a_management_issuer_v1') IS NOT NULL THEN RAISE EXCEPTION 'R37C_A_ALREADY_INSTALLED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_management.observe_self_tls_v2()') AND proowner=to_regrole('r37c_tls_observer_v1') AND prosecdef AND md5(prosrc)='08d193bcee8037992eeb65f29b1c0e63') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_management.read_pending_operation_v1(uuid,text,text)') AND proowner=to_regrole('persona_r37c_management_owner_v1') AND NOT prosecdef AND md5(prosrc)='5f10c9a6c16591721de93e443b5204f7') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_management.store_verified_v1(text,jsonb,bytea,bytea,bytea,text)') AND proowner=to_regrole('persona_r37c_management_owner_v1') AND NOT prosecdef AND md5(prosrc)='fcc24f1e25b74464053d1832c48527d4') THEN RAISE EXCEPTION 'R37C_A_BASELINE_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid IN(to_regrole('persona_r37c_management_owner_v1'),to_regrole('persona_r37c_key_storage_owner_v1'),to_regrole('r37c_enroll_cap_v1'),to_regrole('r37c_revoke_cap_v1')) OR member IN(to_regrole('persona_r37c_management_owner_v1'),to_regrole('persona_r37c_key_storage_owner_v1'),to_regrole('r37c_enroll_cap_v1'),to_regrole('r37c_revoke_cap_v1'))) THEN RAISE EXCEPTION 'R37C_A_BASELINE_MEMBERSHIP_DENIED'; END IF;
END $gate$;
CREATE ROLE r37c_a_control_owner_v1 NOLOGIN NOINHERIT NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOREPLICATION;
CREATE ROLE r37c_a_control_writer_v1 NOLOGIN NOINHERIT NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOREPLICATION;
CREATE ROLE r37c_a_management_issuer_v1 NOLOGIN NOINHERIT NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE NOREPLICATION;
CREATE SCHEMA persona_r37c_control AUTHORIZATION r37c_a_control_owner_v1;
REVOKE ALL ON SCHEMA persona_r37c_control FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA persona_r37c_management TO r37c_a_control_owner_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_management.observe_self_tls_v2() TO r37c_a_control_owner_v1;
SET LOCAL ROLE r37c_a_control_owner_v1;
CREATE TABLE persona_r37c_control.pin_event (
 deployment text NOT NULL CHECK(deployment ~ '^[A-Za-z0-9._:-]{1,128}$'),
 revision bigint NOT NULL CHECK(revision BETWEEN 1 AND 9007199254740991),
 approval_set_id uuid NOT NULL, approval_set_version bigint NOT NULL CHECK(approval_set_version BETWEEN 1 AND 9007199254740991),
 manifest_sha256 text NOT NULL CHECK(manifest_sha256 ~ '^[0-9a-f]{64}$'),
 enabled boolean NOT NULL, manifest jsonb NOT NULL, policy jsonb NOT NULL,
 change_ref uuid NOT NULL UNIQUE, recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 PRIMARY KEY(deployment,revision)
);
CREATE UNIQUE INDEX one_activation ON persona_r37c_control.pin_event(deployment,approval_set_version) WHERE enabled;
CREATE UNIQUE INDEX one_stop ON persona_r37c_control.pin_event(deployment,approval_set_version) WHERE NOT enabled;
CREATE TABLE persona_r37c_control.management_intent (
 approval_id uuid PRIMARY KEY, deployment text NOT NULL, pin_revision bigint NOT NULL,
 kind text NOT NULL CHECK(kind IN ('root_initialize','root_rotate','root_retire','grant_issue','grant_revoke','operation_issue','operation_cancel')),
 expected jsonb NOT NULL CHECK(jsonb_typeof(expected)='object' AND octet_length(expected::text)<=16384),
 change_ref uuid NOT NULL UNIQUE, recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 FOREIGN KEY(deployment,pin_revision) REFERENCES persona_r37c_control.pin_event(deployment,revision)
);
ALTER TABLE persona_r37c_control.pin_event ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_control.pin_event FORCE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_control.management_intent ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_control.management_intent FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_read ON persona_r37c_control.pin_event FOR SELECT TO r37c_a_control_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_r37c_control.pin_event FOR INSERT TO r37c_a_control_owner_v1 WITH CHECK(true);
CREATE POLICY owner_read ON persona_r37c_control.management_intent FOR SELECT TO r37c_a_control_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_r37c_control.management_intent FOR INSERT TO r37c_a_control_owner_v1 WITH CHECK(true);
CREATE FUNCTION persona_r37c_control.reject_mutation() RETURNS trigger LANGUAGE plpgsql SET search_path=pg_catalog AS $f$ BEGIN RAISE EXCEPTION 'R37C_A_IMMUTABLE' USING ERRCODE='42501'; END $f$;
CREATE TRIGGER immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON persona_r37c_control.pin_event FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_control.reject_mutation();
CREATE TRIGGER immutable BEFORE UPDATE OR DELETE OR TRUNCATE ON persona_r37c_control.management_intent FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_control.reject_mutation();
-- Check exact login membership and the real TLS observer, not a caller claim or GUC as proof.
CREATE FUNCTION persona_r37c_control.require_role_v1(cap text) RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 IF cap NOT IN ('r37c_a_control_writer_v1','r37c_a_management_issuer_v1') OR current_setting('role') IS DISTINCT FROM cap OR current_setting('transaction_isolation')<>'read committed' OR persona_r37c_management.observe_self_tls_v2() IS DISTINCT FROM true OR NOT EXISTS(SELECT 1 FROM pg_roles l JOIN pg_auth_members m ON m.member=l.oid JOIN pg_roles e ON e.oid=m.roleid WHERE l.rolname=session_user AND l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND e.rolname=cap AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND m.set_option AND NOT m.inherit_option AND NOT m.admin_option AND (SELECT count(*) FROM pg_auth_members x WHERE x.member=l.oid)=1 AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid)) THEN RAISE EXCEPTION 'R37C_A_ROLE_DENIED' USING ERRCODE='42501'; END IF;
END $f$;
-- Only arrays of scalars or nested arrays; compact serialization for the existing signed-byte vectors.
CREATE FUNCTION persona_r37c_control.compact_v1(v jsonb) RETURNS text LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $f$
DECLARE s text; BEGIN
 IF jsonb_typeof(v)='array' THEN SELECT '['||coalesce(string_agg(persona_r37c_control.compact_v1(x.val),',' ORDER BY x.n),'')||']' INTO s FROM jsonb_array_elements(v) WITH ORDINALITY x(val,n); RETURN s; END IF;
 IF jsonb_typeof(v) IN ('string','number','boolean','null') THEN RETURN v::text; END IF;
 RAISE EXCEPTION 'R37C_A_VECTOR_DENIED';
END $f$;
CREATE FUNCTION persona_r37c_control.approver_vector_v1(a jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $f$
BEGIN
 IF jsonb_typeof(a) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(a))<>5 OR NOT(a ?& ARRAY['binding_id','civilization_id','persona_user_id','public_key_base64','fingerprint']) OR coalesce(a->>'binding_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR coalesce(a->>'persona_user_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR a->>'binding_id'='00000000-0000-0000-0000-000000000000' OR a->>'persona_user_id'='00000000-0000-0000-0000-000000000000' OR jsonb_typeof(a->'civilization_id') IS DISTINCT FROM 'string' OR octet_length(a->>'civilization_id') NOT BETWEEN 1 AND 256 OR coalesce(a->>'public_key_base64','') !~ '^[A-Za-z0-9+/]{59}=$' OR octet_length(decode(a->>'public_key_base64','base64'))<>44 OR encode(decode(a->>'public_key_base64','base64'),'base64') IS DISTINCT FROM a->>'public_key_base64' OR substring(decode(a->>'public_key_base64','base64') FROM 1 FOR 12)<>decode('302a300506032b6570032100','hex') OR encode(sha256(decode(a->>'public_key_base64','base64')),'hex') IS DISTINCT FROM a->>'fingerprint' THEN RAISE EXCEPTION 'R37C_A_APPROVER_DENIED'; END IF;
 RETURN jsonb_build_array(a->'binding_id',a->'civilization_id',a->'persona_user_id',a->'public_key_base64',a->'fingerprint');
END $f$;
CREATE FUNCTION persona_r37c_control.manifest_digest_v1(m jsonb,p jsonb) RETURNS text LANGUAGE plpgsql IMMUTABLE SET search_path=pg_catalog AS $f$
DECLARE av jsonb; bv jsonb; pd text; BEGIN
 IF jsonb_typeof(m) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(m))<>9 OR NOT(m ?& ARRAY['version','deployment','approval_set_id','approval_set_version','approval_set_sha256','prior_manifest_sha256','approved_change_sha256','valid_from_epoch','valid_until_epoch']) OR m->>'version' IS DISTINCT FROM 'persona-r37c-approval-set-release-manifest-v1' OR coalesce(m->>'deployment','') !~ '^[A-Za-z0-9._:-]{1,128}$' OR coalesce(m->>'approval_set_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR m->>'approval_set_id'='00000000-0000-0000-0000-000000000000' OR jsonb_typeof(m->'approval_set_version') IS DISTINCT FROM 'number' OR coalesce(m->>'approval_set_version','') !~ '^[1-9][0-9]{0,15}$' OR (m->>'approval_set_version')::bigint>9007199254740991 OR coalesce(m->>'approved_change_sha256','') !~ '^[0-9a-f]{64}$' OR jsonb_typeof(m->'valid_from_epoch') IS DISTINCT FROM 'number' OR jsonb_typeof(m->'valid_until_epoch') IS DISTINCT FROM 'number' OR coalesce(m->>'valid_from_epoch','') !~ '^[1-9][0-9]{0,15}$' OR coalesce(m->>'valid_until_epoch','') !~ '^[1-9][0-9]{0,15}$' OR (m->>'valid_from_epoch')::bigint>=(m->>'valid_until_epoch')::bigint OR (m->>'valid_until_epoch')::bigint>9007199254740991 OR (CASE WHEN (m->>'approval_set_version')::bigint=1 THEN m->'prior_manifest_sha256' IS DISTINCT FROM 'null'::jsonb ELSE coalesce(m->>'prior_manifest_sha256','') !~ '^[0-9a-f]{64}$' END) THEN RAISE EXCEPTION 'R37C_A_MANIFEST_DENIED'; END IF;
 IF jsonb_typeof(p) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(p))<>6 OR NOT(p ?& ARRAY['deployment','approval_set_id','approval_set_version','active','approver_a','approver_b']) OR p->'active' IS DISTINCT FROM 'true'::jsonb OR p->'deployment' IS DISTINCT FROM m->'deployment' OR p->'approval_set_id' IS DISTINCT FROM m->'approval_set_id' OR p->'approval_set_version' IS DISTINCT FROM m->'approval_set_version' THEN RAISE EXCEPTION 'R37C_A_POLICY_DENIED'; END IF;
 av:=persona_r37c_control.approver_vector_v1(p->'approver_a'); bv:=persona_r37c_control.approver_vector_v1(p->'approver_b');
 IF av->0=bv->0 OR av->1=bv->1 OR av->2=bv->2 OR av->4=bv->4 THEN RAISE EXCEPTION 'R37C_A_APPROVER_INDEPENDENCE_DENIED'; END IF;
 pd:=encode(sha256(convert_to('persona-r37c-management-approval-set-v1','UTF8')||decode('00','hex')||convert_to(persona_r37c_control.compact_v1(jsonb_build_array(p->'deployment',p->'approval_set_id',p->'approval_set_version',av,bv)),'UTF8')),'hex');
 IF pd IS DISTINCT FROM m->>'approval_set_sha256' THEN RAISE EXCEPTION 'R37C_A_POLICY_DIGEST_DENIED'; END IF;
 RETURN encode(sha256(convert_to('persona-r37c-approval-set-release-manifest-v1','UTF8')||decode('00','hex')||convert_to(persona_r37c_control.compact_v1(jsonb_build_array(m->'version',m->'deployment',m->'approval_set_id',m->'approval_set_version',m->'approval_set_sha256',m->'prior_manifest_sha256',m->'approved_change_sha256',m->'valid_from_epoch',m->'valid_until_epoch')),'UTF8')),'hex');
END $f$;
CREATE FUNCTION persona_r37c_control.current_v1(dep text) RETURNS persona_r37c_control.pin_event LANGUAGE plpgsql VOLATILE SET search_path=pg_catalog AS $f$
DECLARE r persona_r37c_control.pin_event%ROWTYPE; BEGIN
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 SELECT * INTO r FROM persona_r37c_control.pin_event WHERE deployment=dep ORDER BY revision DESC LIMIT 1;
 RETURN r;
END $f$;
CREATE FUNCTION persona_r37c_control.active_v1(dep text,hash text DEFAULT NULL) RETURNS persona_r37c_control.pin_event LANGUAGE plpgsql VOLATILE SET search_path=pg_catalog AS $f$
DECLARE r persona_r37c_control.pin_event%ROWTYPE; t bigint; BEGIN
 r:=persona_r37c_control.current_v1(dep); t:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF r.revision IS NULL OR NOT r.enabled OR (hash IS NOT NULL AND r.manifest_sha256 IS DISTINCT FROM hash) OR (r.manifest->>'valid_from_epoch')::bigint>t OR (r.manifest->>'valid_until_epoch')::bigint<=t THEN RAISE EXCEPTION 'R37C_A_STOPPED_OR_STALE' USING ERRCODE='42501'; END IF; RETURN r;
END $f$;
CREATE FUNCTION persona_r37c_control.activate_v1(m jsonb,p jsonb,hash text,prior_revision bigint,change_ref uuid) RETURNS bigint LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r persona_r37c_control.pin_event%ROWTYPE; n bigint; t bigint; BEGIN
 PERFORM persona_r37c_control.require_role_v1('r37c_a_control_writer_v1');
 IF hash IS NULL OR hash IS DISTINCT FROM persona_r37c_control.manifest_digest_v1(m,p) OR change_ref IS NULL OR prior_revision IS NULL OR prior_revision<0 THEN RAISE EXCEPTION 'R37C_A_ACTIVATE_DENIED' USING ERRCODE='42501'; END IF;
 r:=persona_r37c_control.current_v1(m->>'deployment'); t:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF (m->>'valid_from_epoch')::bigint>t OR (m->>'valid_until_epoch')::bigint<=t OR prior_revision IS DISTINCT FROM coalesce(r.revision,0) OR (r.revision IS NULL AND (m->>'approval_set_version')::bigint<>1) OR (r.revision IS NOT NULL AND ((m->>'approval_set_version')::bigint<>r.approval_set_version+1 OR (m->>'approval_set_id')::uuid<>r.approval_set_id OR m->>'prior_manifest_sha256' IS DISTINCT FROM r.manifest_sha256 OR hash=r.manifest_sha256)) THEN RAISE EXCEPTION 'R37C_A_CAS_DENIED' USING ERRCODE='42501'; END IF;
 n:=prior_revision+1;
 INSERT INTO persona_r37c_control.pin_event(deployment,revision,approval_set_id,approval_set_version,manifest_sha256,enabled,manifest,policy,change_ref) VALUES(m->>'deployment',n,(m->>'approval_set_id')::uuid,(m->>'approval_set_version')::bigint,hash,true,m,p,change_ref); RETURN n;
END $f$;
CREATE FUNCTION persona_r37c_control.stop_v1(dep text,prior_revision bigint,hash text,change_ref uuid) RETURNS bigint LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r persona_r37c_control.pin_event%ROWTYPE; BEGIN
 PERFORM persona_r37c_control.require_role_v1('r37c_a_control_writer_v1'); r:=persona_r37c_control.current_v1(dep);
 IF r.revision IS NULL OR NOT r.enabled OR r.revision IS DISTINCT FROM prior_revision OR r.manifest_sha256 IS DISTINCT FROM hash OR change_ref IS NULL THEN RAISE EXCEPTION 'R37C_A_CAS_DENIED' USING ERRCODE='42501'; END IF;
 INSERT INTO persona_r37c_control.pin_event(deployment,revision,approval_set_id,approval_set_version,manifest_sha256,enabled,manifest,policy,change_ref) VALUES(r.deployment,r.revision+1,r.approval_set_id,r.approval_set_version,r.manifest_sha256,false,r.manifest,r.policy,change_ref); RETURN r.revision+1;
END $f$;
CREATE FUNCTION persona_r37c_control.record_intent_v1(k text,b jsonb,prior_revision bigint,change_ref uuid) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r persona_r37c_control.pin_event%ROWTYPE; id uuid; BEGIN
 PERFORM persona_r37c_control.require_role_v1('r37c_a_control_writer_v1'); r:=persona_r37c_control.active_v1(b->>'deployment'); id:=(b->>'approval_id')::uuid;
 IF r.revision IS DISTINCT FROM prior_revision OR id IS NULL OR change_ref IS NULL OR b->>'approval_set_id' IS DISTINCT FROM r.approval_set_id::text OR b->>'approval_set_version' IS DISTINCT FROM r.approval_set_version::text OR b->>'approval_set_sha256' IS DISTINCT FROM r.manifest->>'approval_set_sha256' OR b->>'version' IS DISTINCT FROM 'persona-r37c-management-'||replace(k,'_','-')||'-v1' OR coalesce(b->>'issued_at','') !~ '^[1-9][0-9]{0,15}$' OR coalesce(b->>'expires_at','') !~ '^[1-9][0-9]{0,15}$' OR (b->>'expires_at')::bigint<=extract(epoch FROM clock_timestamp()) OR (b->>'issued_at')::bigint<(r.manifest->>'valid_from_epoch')::bigint OR (b->>'expires_at')::bigint>(r.manifest->>'valid_until_epoch')::bigint THEN RAISE EXCEPTION 'R37C_A_INTENT_DENIED' USING ERRCODE='42501'; END IF;
 INSERT INTO persona_r37c_control.management_intent(approval_id,deployment,pin_revision,kind,expected,change_ref) VALUES(id,r.deployment,r.revision,k,b,change_ref); RETURN id;
END $f$;
-- Internal owner calls only. Runtime never reads tables; pin observation is a limited projection.
CREATE FUNCTION persona_r37c_control.require_pin_v1(dep text,hash text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN PERFORM persona_r37c_control.active_v1(dep,hash); RETURN true; END $f$;
CREATE FUNCTION persona_r37c_control.read_pin_v1(dep text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r persona_r37c_control.pin_event%ROWTYPE; BEGIN
 r:=persona_r37c_control.active_v1(dep); RETURN jsonb_build_object('deployment',r.deployment,'manifest_sha256',r.manifest_sha256,'enabled',true);
END $f$;
CREATE FUNCTION persona_r37c_control.issuer_context_v1(dep text,k text,id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r persona_r37c_control.pin_event%ROWTYPE; i persona_r37c_control.management_intent%ROWTYPE; BEGIN
 PERFORM persona_r37c_control.require_role_v1('r37c_a_management_issuer_v1'); r:=persona_r37c_control.active_v1(dep);
 SELECT * INTO STRICT i FROM persona_r37c_control.management_intent WHERE approval_id=id AND deployment=dep AND pin_revision=r.revision AND kind=k;
 IF (i.expected->>'expires_at')::bigint<=extract(epoch FROM clock_timestamp()) THEN RAISE EXCEPTION 'R37C_A_INTENT_EXPIRED' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('expected',i.expected,'manifest',r.manifest,'policy',r.policy,'pin',jsonb_build_object('deployment',r.deployment,'approval_set_id',r.approval_set_id,'approval_set_version',r.approval_set_version,'manifest_sha256',r.manifest_sha256,'enabled',true));
END $f$;
REVOKE ALL ON ALL TABLES IN SCHEMA persona_r37c_control FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA persona_r37c_control FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA persona_r37c_control TO r37c_a_control_writer_v1,r37c_a_management_issuer_v1,persona_r37c_management_owner_v1,persona_r37c_key_storage_owner_v1,r37c_enroll_cap_v1,r37c_revoke_cap_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_control.activate_v1(jsonb,jsonb,text,bigint,uuid),persona_r37c_control.stop_v1(text,bigint,text,uuid),persona_r37c_control.record_intent_v1(text,jsonb,bigint,uuid) TO r37c_a_control_writer_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_control.issuer_context_v1(text,text,uuid) TO r37c_a_management_issuer_v1,persona_r37c_management_owner_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_control.require_role_v1(text) TO persona_r37c_management_owner_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_control.require_pin_v1(text,text) TO persona_r37c_management_owner_v1,persona_r37c_key_storage_owner_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_control.read_pin_v1(text) TO r37c_enroll_cap_v1,r37c_revoke_cap_v1;
RESET ROLE;
-- The dedicated issuer cannot become the owner or call any raw owner writer.
SET LOCAL ROLE persona_r37c_management_owner_v1;
CREATE FUNCTION persona_r37c_management.a_issue_v1(k text,b jsonb,raw bytea,a bytea,z bytea,manifest text) RETURNS text LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE c jsonb; BEGIN
 PERFORM persona_r37c_control.require_role_v1('r37c_a_management_issuer_v1');
 c:=persona_r37c_control.issuer_context_v1(b->>'deployment',k,(b->>'approval_id')::uuid);
 IF c->'expected' IS DISTINCT FROM b OR c->'pin'->>'manifest_sha256' IS DISTINCT FROM manifest THEN RAISE EXCEPTION 'R37C_A_INTENT_MISMATCH' USING ERRCODE='42501'; END IF;
 RETURN persona_r37c_management.store_verified_v1(k,b,raw,a,z,manifest);
END $f$;
CREATE FUNCTION persona_r37c_management.a_ready_v1(dep text,k text,id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE c jsonb; e jsonb; BEGIN
 PERFORM persona_r37c_control.require_role_v1('r37c_a_management_issuer_v1'); c:=persona_r37c_control.issuer_context_v1(dep,k,id); e:=persona_r37c_management.assert_ready_v1(id);
 IF e->'body' IS DISTINCT FROM c->'expected' OR e->>'manifest_sha256' IS DISTINCT FROM c->'pin'->>'manifest_sha256' THEN RAISE EXCEPTION 'R37C_A_INTENT_MISMATCH' USING ERRCODE='42501'; END IF; RETURN e;
END $f$;
-- Deferred SECURITY DEFINER guards use the same lock through actual COMMIT, including direct owner paths.
CREATE FUNCTION persona_r37c_management.a_pin_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 PERFORM persona_r37c_control.require_pin_v1(NEW.deployment,NEW.manifest_sha256); RETURN NULL;
END $f$;
CREATE CONSTRAINT TRIGGER a_pin_commit_guard AFTER INSERT ON persona_r37c_management.management_evidence DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_management.a_pin_guard_v1();
CREATE FUNCTION persona_r37c_management.a_consumption_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE r record; BEGIN
 SELECT deployment,manifest_sha256 INTO STRICT r FROM persona_r37c_management.management_operation WHERE body->>'operation_ref'=NEW.management_operation_id::text;
 PERFORM persona_r37c_control.require_pin_v1(r.deployment,r.manifest_sha256); RETURN NULL;
END $f$;
REVOKE ALL ON FUNCTION persona_r37c_management.a_issue_v1(text,jsonb,bytea,bytea,bytea,text),persona_r37c_management.a_ready_v1(text,text,uuid),persona_r37c_management.a_pin_guard_v1(),persona_r37c_management.a_consumption_guard_v1() FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA persona_r37c_management TO r37c_a_management_issuer_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_management.a_issue_v1(text,jsonb,bytea,bytea,bytea,text),persona_r37c_management.a_ready_v1(text,text,uuid) TO r37c_a_management_issuer_v1;
RESET ROLE;
CREATE CONSTRAINT TRIGGER a_pin_commit_guard AFTER INSERT ON persona_r37c_keys.authorization_consumption DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_management.a_consumption_guard_v1();
DO $acl$ DECLARE r text; BEGIN
 FOREACH r IN ARRAY ARRAY['r37c_a_control_writer_v1','r37c_a_management_issuer_v1','r37c_enroll_cap_v1','r37c_revoke_cap_v1'] LOOP
  IF EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace IN('persona_r37c_control'::regnamespace,'persona_r37c_management'::regnamespace,'persona_r37c_keys'::regnamespace) AND c.relkind IN('r','p','v','m') AND (has_table_privilege(r,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege(r,c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) OR has_schema_privilege(r,'persona_r37c_control','CREATE') OR pg_has_role(r,'r37c_a_control_owner_v1','MEMBER') THEN RAISE EXCEPTION 'R37C_A_ACL_DENIED'; END IF;
 END LOOP;
 IF has_function_privilege('r37c_a_management_issuer_v1','persona_r37c_control.activate_v1(jsonb,jsonb,text,bigint,uuid)','EXECUTE') OR has_function_privilege('r37c_a_control_writer_v1','persona_r37c_management.a_issue_v1(text,jsonb,bytea,bytea,bytea,text)','EXECUTE') OR has_function_privilege('r37c_enroll_cap_v1','persona_r37c_control.stop_v1(text,bigint,text,uuid)','EXECUTE') OR has_function_privilege('r37c_revoke_cap_v1','persona_r37c_control.stop_v1(text,bigint,text,uuid)','EXECUTE') THEN RAISE EXCEPTION 'R37C_A_CROSS_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
