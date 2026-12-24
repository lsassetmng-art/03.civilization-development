-- Owner-only operation read. No login, runtime grant, consumption, or delivery write.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='25s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR session_user<>current_user OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('personaos.r37c_b_execution_read_install_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_B_EXEC_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.find_execution_appointment_v4(uuid,text,uuid,text,text)') AND proowner=to_regrole('persona_admin_storage_owner_v1') AND NOT prosecdef AND md5(prosrc)='41902dd7d8f9bc225b51fa9e9cd03717') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.read_v4_key_boundary_v1(text,text,text,text,text,uuid,text,uuid,boolean)') AND proowner=to_regrole('persona_r37c_key_storage_owner_v1') AND NOT prosecdef AND md5(prosrc)='092a3c7b39596eee0d277487c4c31aa7') THEN RAISE EXCEPTION 'R37C_B_EXEC_BASELINE_DENIED'; END IF;
END $gate$;
SET LOCAL ROLE persona_r37c_key_storage_owner_v1;
CREATE FUNCTION persona_r37c_keys.b_active_execution_key_v1(dep text,pin text,fp text,rc text,bid uuid,cid text,uid uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.read_v4_key_boundary_v1(text,text,text,text,text,uuid,text,uuid,boolean)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='092a3c7b39596eee0d277487c4c31aa7') THEN RAISE EXCEPTION 'R37C_B_EXEC_DRIFT'; END IF;
 RETURN persona_r37c_keys.read_v4_key_boundary_v1(dep,pin,fp,'execution_operation',rc,bid,cid,uid,false);
END $f$;
REVOKE ALL ON FUNCTION persona_r37c_keys.b_active_execution_key_v1(text,text,text,text,uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION persona_r37c_keys.b_active_execution_key_v1(text,text,text,text,uuid,text,uuid) TO persona_admin_storage_owner_v1;
RESET ROLE;
SET LOCAL ROLE persona_admin_storage_owner_v1;
CREATE FUNCTION persona_admin.b_read_active_execution_v1(dep text,pin text,fp text,rc text,bid uuid,cid text,uid uuid,aid uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE k jsonb; a uuid; BEGIN
 IF current_user<>'persona_admin_storage_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR aid IS NULL OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_admin.find_execution_appointment_v4(uuid,text,uuid,text,text)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='41902dd7d8f9bc225b51fa9e9cd03717') THEN RAISE EXCEPTION 'R37C_B_EXEC_READ_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 k:=persona_r37c_keys.b_active_execution_key_v1(dep,pin,fp,rc,bid,cid,uid);
 a:=persona_admin.find_execution_appointment_v4(bid,cid,uid,rc,fp);
 IF k IS NULL OR a IS DISTINCT FROM aid OR NOT EXISTS(SELECT 1 FROM persona_admin.execution_appointment_evidence_v4 x WHERE x.event_id=a AND x.body->>'deployment'=dep AND x.subject_operation_key_sha256=fp) THEN RAISE EXCEPTION 'R37C_B_EXEC_APPOINTMENT_DENIED'; END IF;
 RETURN jsonb_build_object('appointment_id',a,'key',k);
END $f$;
REVOKE ALL ON FUNCTION persona_admin.b_read_active_execution_v1(text,text,text,text,uuid,text,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE (p.oid='persona_admin.b_read_active_execution_v1(text,text,text,text,uuid,text,uuid,uuid)'::regprocedure AND a.grantee<>p.proowner) OR (p.oid='persona_r37c_keys.b_active_execution_key_v1(text,text,text,text,uuid,text,uuid)'::regprocedure AND (a.grantee NOT IN(p.proowner,'persona_admin_storage_owner_v1'::regrole) OR (a.grantee<>p.proowner AND a.is_grantable)))) THEN RAISE EXCEPTION 'R37C_B_EXEC_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
