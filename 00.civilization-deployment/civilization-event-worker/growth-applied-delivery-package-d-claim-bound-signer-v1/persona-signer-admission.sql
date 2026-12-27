-- Independent signer admission journal. Installation does not create LOGINs or expose a signing API.
-- Deliberately no lifecycle/fence advisory lock: the caller's issuance transaction already owns both locks.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='30s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR session_user<>current_user OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('server_encoding')<>'UTF8' OR current_setting('persona.r37d_signer_install_approved',true) IS DISTINCT FROM 'yes' THEN RAISE EXCEPTION 'R37D_SIGNER_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='persona_r37c_delivery_owner_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('persona_r37c_delivery_owner_v1') OR roleid=to_regrole('persona_r37c_delivery_owner_v1')) OR NOT EXISTS(SELECT 1 FROM pg_namespace WHERE nspname='persona_r37c_delivery' AND nspowner=to_regrole('persona_r37c_delivery_owner_v1')) THEN RAISE EXCEPTION 'R37D_SIGNER_BASELINE_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES ('persona_r37c_delivery.issue_claim_guard_v1()','a081d354d3d41f99ad081570af4a1291'),('persona_r37c_delivery.issue_record_guard_v1()','e79fd36ab41947a7edb49c9700a3d7dd'),('persona_r37c_delivery.vector_v1(jsonb,text[])','26304f35b9fd3460459421b797e07e05'),('persona_r37c_delivery.exact_keys_v1(jsonb,text[])','4889ade4193d7f8cabeff05f9fc09e11'),('persona_r37c_delivery.pick_v1(jsonb,text[])','a5bba94604a58d4b406c15696cf71b46'),('persona_r37c_delivery.immutable_v1()','bd3dd6948c81bd215eb51ce5fbaa985d')) x(sig,body) WHERE NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(x.sig) AND md5(p.prosrc)=x.body AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND NOT p.prosecdef)) THEN RAISE EXCEPTION 'R37D_SIGNER_SOURCE_DENIED'; END IF;
 LOCK TABLE persona_r37c_delivery.permit_issue_claim_v1,persona_r37c_delivery.permit_issue_record_v1 IN SHARE ROW EXCLUSIVE MODE;
 IF EXISTS(SELECT 1 FROM persona_r37c_delivery.permit_issue_claim_v1) OR EXISTS(SELECT 1 FROM persona_r37c_delivery.permit_issue_record_v1) THEN RAISE EXCEPTION 'R37D_SIGNER_HISTORY_IMPORT_REQUIRED'; END IF;
END $gate$;
CREATE ROLE r37d_c_sign_persona_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE r37d_c_sign_civilization_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
SET LOCAL ROLE persona_r37c_delivery_owner_v1;
CREATE TABLE persona_r37c_delivery.signer_admission_v1(
 operation_id uuid PRIMARY KEY REFERENCES persona_r37c_delivery.permit_issue_claim_v1(operation_id),
 admission_id uuid NOT NULL UNIQUE, destination text NOT NULL CHECK(destination IN('persona','civilization')),
 canonical_sha256 text NOT NULL UNIQUE CHECK(canonical_sha256~'^[0-9a-f]{64}$'),
 admitted_at bigint NOT NULL CHECK(admitted_at>0), writer_xid xid8 NOT NULL DEFAULT pg_current_xact_id());
ALTER TABLE persona_r37c_delivery.signer_admission_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_delivery.signer_admission_v1 FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_read ON persona_r37c_delivery.signer_admission_v1 FOR SELECT TO persona_r37c_delivery_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_r37c_delivery.signer_admission_v1 FOR INSERT TO persona_r37c_delivery_owner_v1 WITH CHECK(true);
CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON persona_r37c_delivery.signer_admission_v1 FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON persona_r37c_delivery.signer_admission_v1 FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
-- The selected role is derived from the fixed SET LOCAL ROLE, not a caller-supplied destination.
-- Read committed rows without taking the existing issuer's advisory locks. No arbitrary SQL or signing material.
CREATE FUNCTION persona_r37c_delivery.signer_claim_body_v1(op uuid,digest text,side text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE c persona_r37c_delivery.permit_issue_claim_v1%ROWTYPE; r persona_r37c_delivery.global_reservation_v1%ROWTYPE; t bigint; raw bytea; ks text[]:=ARRAY['version','destination','deployment','signing_key_sha256','intent_id','world','event_id','wire_sha256','stage','operation_id','operation_sha256','grant_id','grant_sha256','manifest_sha256','command_sha256','reservation_expires_at','reserved_at','fence_revision','fence_sha256','permit_id','prior_operation_id','prior_nonexecution_sha256','issued_at','expires_at']; sk text[]:=ARRAY['deployment','intent_id','world','event_id','wire_sha256','stage','operation_id','operation_sha256','grant_id','grant_sha256']; BEGIN
 IF op IS NULL OR op='00000000-0000-0000-0000-000000000000'::uuid OR coalesce(digest,'')!~'^[0-9a-f]{64}$' OR side IS NULL OR side NOT IN('persona','civilization') OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R37D_SIGNER_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO c FROM persona_r37c_delivery.permit_issue_claim_v1 x WHERE x.operation_id=op;
 SELECT * INTO r FROM persona_r37c_delivery.global_reservation_v1 x WHERE x.operation_id=op;
 t:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF c.operation_id IS NULL OR r.operation_id IS NULL OR c.writer_xid=pg_current_xact_id() OR r.writer_xid=pg_current_xact_id() OR pg_xact_status(c.writer_xid) IS DISTINCT FROM 'committed' OR pg_xact_status(r.writer_xid) IS DISTINCT FROM 'committed' OR EXISTS(SELECT 1 FROM persona_r37c_delivery.permit_issue_record_v1 x WHERE x.operation_id=op) OR c.canonical_sha256 IS DISTINCT FROM digest OR c.body->>'destination' IS DISTINCT FROM side OR c.body->>'operation_id' IS DISTINCT FROM op::text OR persona_r37c_delivery.exact_keys_v1(c.body,ks) IS DISTINCT FROM true OR persona_r37c_delivery.pick_v1(c.body,sk) IS DISTINCT FROM r.request->'selector' OR c.body->>'command_sha256' IS DISTINCT FROM r.request->>'command_sha256' OR c.body->>'manifest_sha256' IS DISTINCT FROM r.request->>'manifest_sha256' OR c.body->'reservation_expires_at' IS DISTINCT FROM r.request->'expires_at' OR (c.body->>'reserved_at')::bigint IS DISTINCT FROM r.reserved_at OR c.claimed_at>t OR t<(c.body->>'issued_at')::bigint OR t>=(c.body->>'expires_at')::bigint THEN RAISE EXCEPTION 'R37D_SIGNER_DENIED' USING ERRCODE='42501'; END IF;
 raw:=convert_to('r37c-c-destination-permit-v1','UTF8')||decode('00','hex')||persona_r37c_delivery.vector_v1(c.body,ks);
 IF encode(sha256(raw),'hex') IS DISTINCT FROM digest THEN RAISE EXCEPTION 'R37D_SIGNER_DENIED' USING ERRCODE='42501'; END IF;
 RETURN c.body;
END $f$;
CREATE FUNCTION persona_r37c_delivery.signer_admit_v1(op uuid,digest text,admission uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE side text; b jsonb; BEGIN
 side:=CASE current_setting('role') WHEN 'r37d_c_sign_persona_v1' THEN 'persona' WHEN 'r37d_c_sign_civilization_v1' THEN 'civilization' ELSE NULL END;
 b:=persona_r37c_delivery.signer_claim_body_v1(op,digest,side);
 IF admission IS NULL OR admission='00000000-0000-0000-0000-000000000000'::uuid OR admission=op THEN RAISE EXCEPTION 'R37D_SIGNER_DENIED' USING ERRCODE='42501'; END IF;
 INSERT INTO persona_r37c_delivery.signer_admission_v1(operation_id,admission_id,destination,canonical_sha256,admitted_at) VALUES(op,admission,side,digest,floor(extract(epoch FROM clock_timestamp()))::bigint);
 RETURN jsonb_build_object('state','pending','admission_id',admission,'operation_id',op,'canonical_sha256',digest,'body',b);
END $f$;
CREATE FUNCTION persona_r37c_delivery.signer_observe_v1(op uuid,digest text,admission uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE side text; b jsonb; a persona_r37c_delivery.signer_admission_v1%ROWTYPE; BEGIN
 side:=CASE current_setting('role') WHEN 'r37d_c_sign_persona_v1' THEN 'persona' WHEN 'r37d_c_sign_civilization_v1' THEN 'civilization' ELSE NULL END;
 b:=persona_r37c_delivery.signer_claim_body_v1(op,digest,side);
 SELECT * INTO a FROM persona_r37c_delivery.signer_admission_v1 x WHERE x.operation_id=op;
 IF a.operation_id IS NULL OR a.admission_id IS DISTINCT FROM admission OR a.canonical_sha256 IS DISTINCT FROM digest OR a.destination IS DISTINCT FROM side OR a.writer_xid=pg_current_xact_id() OR pg_xact_status(a.writer_xid) IS DISTINCT FROM 'committed' THEN RAISE EXCEPTION 'R37D_SIGNER_DENIED' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('state','committed','admission_id',admission,'operation_id',op,'canonical_sha256',digest,'body',b);
END $f$;
REVOKE ALL ON persona_r37c_delivery.signer_admission_v1 FROM PUBLIC;
REVOKE ALL ON FUNCTION persona_r37c_delivery.signer_claim_body_v1(uuid,text,text),persona_r37c_delivery.signer_admit_v1(uuid,text,uuid),persona_r37c_delivery.signer_observe_v1(uuid,text,uuid) FROM PUBLIC;
GRANT USAGE ON SCHEMA persona_r37c_delivery TO r37d_c_sign_persona_v1,r37d_c_sign_civilization_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.signer_admit_v1(uuid,text,uuid),persona_r37c_delivery.signer_observe_v1(uuid,text,uuid) TO r37d_c_sign_persona_v1,r37d_c_sign_civilization_v1;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid='persona_r37c_delivery.signer_admission_v1'::regclass AND a.grantee<>c.relowner) OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN('persona_r37c_delivery.signer_claim_body_v1(uuid,text,text)'::regprocedure,'persona_r37c_delivery.signer_admit_v1(uuid,text,uuid)'::regprocedure,'persona_r37c_delivery.signer_observe_v1(uuid,text,uuid)'::regprocedure) AND a.grantee<>p.proowner AND (p.proname='signer_claim_body_v1' OR a.grantee NOT IN('r37d_c_sign_persona_v1'::regrole,'r37d_c_sign_civilization_v1'::regrole) OR a.is_grantable OR a.privilege_type<>'EXECUTE')) THEN RAISE EXCEPTION 'R37D_SIGNER_ACL_DENIED'; END IF;
END $acl$;
RESET ROLE;
COMMIT;
