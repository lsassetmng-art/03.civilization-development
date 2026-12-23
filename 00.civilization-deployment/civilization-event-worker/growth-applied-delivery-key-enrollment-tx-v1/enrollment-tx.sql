-- Isolated, owner-only TX proof extension. No production grant or login.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='25s';
DO $gate$ DECLARE role_name text; BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('transaction_isolation')<>'read committed' OR current_setting('personaos.r37c_enrollment_tx_install_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_TX_INSTALL_DENIED'; END IF;
 FOREACH role_name IN ARRAY ARRAY['persona_r37c_key_storage_owner_v1','persona_r37c_management_owner_v1'] LOOP
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=role_name AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole(role_name) OR roleid=to_regrole(role_name)) THEN RAISE EXCEPTION 'R37C_TX_OWNER_DENIED'; END IF;
 END LOOP;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 LOCK TABLE persona_r37c_keys.authorization_consumption,persona_r37c_management.management_evidence IN ACCESS EXCLUSIVE MODE;
 IF to_regclass('persona_r37c_keys.authorization_tx_witness') IS NOT NULL OR (SELECT count(*) FROM pg_class WHERE oid IN ('persona_r37c_keys.authorization_consumption'::regclass,'persona_r37c_management.management_evidence'::regclass) AND relrowsecurity AND relforcerowsecurity AND relkind='r')<>2
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.store_verified_enrollment(bytea,bytea,bytea,bytea,text)') AND proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='0542a1535d43d76a7e1f72dbade264a1')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.store_verified_revocation(bytea,bytea)') AND proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='9fea78b7e0549bec2bcca2c30cbf60b5')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.read_storage_evidence_v1(text,uuid)') AND proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='d410ee7d477ad6b40914bf14676ded23')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.require_storage_fresh_v1(text,uuid)') AND proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='b835bf57c3b66244ef61904b18fb90b1')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_management.read_pending_operation_v1(uuid,text,text)') AND proowner='persona_r37c_management_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='5f10c9a6c16591721de93e443b5204f7')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_management.read_current_root_v1(text,text)') AND proowner='persona_r37c_management_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='9a682b3993a6e83e91c66cfd79b41b4b')
 THEN RAISE EXCEPTION 'R37C_TX_BASELINE_DENIED'; END IF;
END $gate$;
-- The existing consumption table is still sole authorization truth; this is a transaction witness only.
SET LOCAL ROLE persona_r37c_key_storage_owner_v1;
CREATE TABLE persona_r37c_keys.authorization_tx_witness (
 authorization_id uuid PRIMARY KEY REFERENCES persona_r37c_keys.authorization_consumption(authorization_id),
 transaction_id xid8 NOT NULL, backend_pid integer NOT NULL CHECK(backend_pid>0)
);
ALTER TABLE persona_r37c_keys.authorization_tx_witness ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_keys.authorization_tx_witness FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_read ON persona_r37c_keys.authorization_tx_witness FOR SELECT TO persona_r37c_key_storage_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_r37c_keys.authorization_tx_witness FOR INSERT TO persona_r37c_key_storage_owner_v1 WITH CHECK(true);
CREATE POLICY management_read ON persona_r37c_keys.authorization_tx_witness FOR SELECT TO persona_r37c_management_owner_v1 USING(true);
CREATE TRIGGER immutable_statement BEFORE UPDATE OR DELETE OR TRUNCATE ON persona_r37c_keys.authorization_tx_witness FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_keys.reject_mutation();
REVOKE ALL ON persona_r37c_keys.authorization_tx_witness FROM PUBLIC,anon,authenticated,service_role;
GRANT SELECT(authorization_id,transaction_id,backend_pid) ON persona_r37c_keys.authorization_tx_witness TO persona_r37c_management_owner_v1;
GRANT SELECT(authorization_id,key_binding_id,operation,root_version,root_fingerprint,signed_sha256) ON persona_r37c_keys.authorization_consumption TO persona_r37c_management_owner_v1;
CREATE FUNCTION persona_r37c_keys.store_enrollment_with_tx_v1(ref uuid,raw bytea,sig bytea,proof bytea,proof_sig bytea,pub text) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE k uuid; a_id uuid; BEGIN
 IF current_user<>'persona_r37c_key_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR ref IS NULL THEN RAISE EXCEPTION 'R37C_TX_WRITE_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 k:=persona_r37c_keys.store_verified_enrollment(raw,sig,proof,proof_sig,pub);
 SELECT authorization_id INTO STRICT a_id FROM persona_r37c_keys.authorization_consumption WHERE management_operation_id=ref AND key_binding_id=k AND operation='ENROLL' AND signed_sha256=encode(sha256(raw||sig),'hex');
 INSERT INTO persona_r37c_keys.authorization_tx_witness(authorization_id,transaction_id,backend_pid) VALUES(a_id,pg_current_xact_id(),pg_backend_pid());
 RETURN k;
END $f$;
CREATE FUNCTION persona_r37c_keys.store_revocation_with_tx_v1(ref uuid,raw bytea,sig bytea) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE k uuid; a_id uuid; BEGIN
 IF current_user<>'persona_r37c_key_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR ref IS NULL THEN RAISE EXCEPTION 'R37C_TX_WRITE_DENIED' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 k:=persona_r37c_keys.store_verified_revocation(raw,sig);
 SELECT authorization_id INTO STRICT a_id FROM persona_r37c_keys.authorization_consumption WHERE management_operation_id=ref AND key_binding_id=k AND operation='REVOKE' AND signed_sha256=encode(sha256(raw||sig),'hex');
 INSERT INTO persona_r37c_keys.authorization_tx_witness(authorization_id,transaction_id,backend_pid) VALUES(a_id,pg_current_xact_id(),pg_backend_pid());
 RETURN k;
END $f$;
REVOKE ALL ON FUNCTION persona_r37c_keys.store_enrollment_with_tx_v1(uuid,bytea,bytea,bytea,bytea,text),persona_r37c_keys.store_revocation_with_tx_v1(uuid,bytea,bytea) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
SET LOCAL ROLE persona_r37c_management_owner_v1;
CREATE FUNCTION persona_r37c_management.read_consumed_operation_v1(ref uuid,dep text,manifest text,auth uuid,digest text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE o persona_r37c_management.management_evidence%ROWTYPE; g persona_r37c_management.management_evidence%ROWTYPE; r jsonb; t bigint; BEGIN
 PERFORM persona_r37c_management.lock_v1();
 t:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 SELECT * INTO o FROM persona_r37c_management.management_operation WHERE deployment=dep AND body->>'operation_ref'=ref::text;
 IF o.approval_id IS NULL OR o.manifest_sha256 IS DISTINCT FROM manifest OR (o.body->>'valid_from_epoch')::bigint>t OR (o.body->>'valid_until_epoch')::bigint<=t OR EXISTS(SELECT 1 FROM persona_r37c_management.operation_cancellation x WHERE x.body->>'operation_ref'=ref::text) THEN RAISE EXCEPTION 'R37C_MANAGEMENT_OPERATION_DENIED' USING ERRCODE='42501'; END IF;
 IF auth IS NULL OR coalesce(digest,'') !~ '^[0-9a-f]{64}$' OR NOT EXISTS(SELECT 1 FROM persona_r37c_keys.authorization_consumption c JOIN persona_r37c_keys.authorization_tx_witness w ON w.authorization_id=c.authorization_id WHERE c.management_operation_id=ref AND c.authorization_id=auth AND c.authorization_id=(o.body->'expected'->>(CASE WHEN o.body->>'kind'='enroll' THEN 'enrollment_id' ELSE 'revocation_id' END))::uuid AND c.key_binding_id=(o.body->'expected'->>'key_binding_id')::uuid AND c.operation=upper(o.body->>'kind') AND c.root_version=(o.body->>'root_version')::bigint AND c.root_fingerprint=o.body->>'root_fingerprint' AND c.signed_sha256=digest AND w.transaction_id=pg_current_xact_id() AND w.backend_pid=pg_backend_pid()) THEN RAISE EXCEPTION 'R37C_TX_CONSUMED_DENIED' USING ERRCODE='42501'; END IF;
 r:=persona_r37c_management.read_current_root_v1(dep,manifest);
 IF r->'root_version' IS DISTINCT FROM o.body->'root_version' OR r->'root_fingerprint' IS DISTINCT FROM o.body->'root_fingerprint' THEN RAISE EXCEPTION 'R37C_MANAGEMENT_ROOT_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO g FROM persona_r37c_management.manager_grant WHERE deployment=dep AND body->>'grant_id'=o.body->'manager'->>'grant_id';
 IF g.approval_id IS NULL OR g.manifest_sha256 IS DISTINCT FROM manifest OR g.evidence_sha256 IS DISTINCT FROM o.body->>'grant_evidence_sha256' OR (g.body->>'valid_from_epoch')::bigint>t OR (g.body->>'valid_until_epoch')::bigint<=t OR g.body->>'scope' NOT IN (o.body->>'kind','enroll_revoke') OR EXISTS(SELECT 1 FROM persona_r37c_management.manager_grant_revocation x WHERE x.body->>'grant_id'=g.body->>'grant_id') THEN RAISE EXCEPTION 'R37C_MANAGEMENT_GRANT_DENIED' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('operation_ref',o.body->'operation_ref','kind',o.body->'kind','expected',o.body->'expected','manager',o.body->'manager');
END $f$;
REVOKE ALL ON FUNCTION persona_r37c_management.read_consumed_operation_v1(uuid,text,text,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) x WHERE p.oid IN ('persona_r37c_keys.store_enrollment_with_tx_v1(uuid,bytea,bytea,bytea,bytea,text)'::regprocedure,'persona_r37c_keys.store_revocation_with_tx_v1(uuid,bytea,bytea)'::regprocedure,'persona_r37c_management.read_consumed_operation_v1(uuid,text,text,uuid,text)'::regprocedure) AND (x.grantee<>p.proowner OR p.prosecdef)) THEN RAISE EXCEPTION 'R37C_TX_ACL_DENIED'; END IF;
 IF has_column_privilege('persona_r37c_management_owner_v1','persona_r37c_keys.authorization_consumption','signed_bytes','SELECT') OR has_table_privilege('persona_r37c_management_owner_v1','persona_r37c_keys.authorization_tx_witness','INSERT,UPDATE,DELETE,TRUNCATE') THEN RAISE EXCEPTION 'R37C_TX_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
