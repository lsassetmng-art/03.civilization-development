-- R37C fixed enrollment/revocation capabilities. Isolated install approval only; no LOGIN or membership assignment.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='25s';
DO $gate$ DECLARE r text; BEGIN
 IF current_user<>'postgres' OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('transaction_isolation')<>'read committed' OR current_setting('personaos.r37c_enrollment_cap_install_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_CAP_INSTALL_DENIED'; END IF;
 FOREACH r IN ARRAY ARRAY['persona_r37c_key_storage_owner_v1','persona_r37c_management_owner_v1'] LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=r AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole(r) OR roleid=to_regrole(r)) THEN RAISE EXCEPTION 'R37C_CAP_OWNER_DENIED'; END IF;
 END LOOP;
 PERFORM pg_advisory_xact_lock(12400421002::bigint);
 LOCK TABLE persona_r37c_keys.authorization_consumption,persona_r37c_keys.authorization_tx_witness,persona_r37c_management.management_evidence IN ACCESS EXCLUSIVE MODE;
 IF to_regrole('r37c_tls_observer_v1') IS NOT NULL OR to_regprocedure('persona_r37c_management.observe_self_tls_v2()') IS NOT NULL OR to_regrole('r37c_enroll_cap_v1') IS NOT NULL OR to_regrole('r37c_revoke_cap_v1') IS NOT NULL OR EXISTS(SELECT 1 FROM pg_proc WHERE pronamespace IN('persona_r37c_management'::regnamespace,'persona_r37c_keys'::regnamespace) AND proname LIKE 'cap_%') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.store_enrollment_with_tx_v1(uuid,bytea,bytea,bytea,bytea,text)') AND proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='c499294fcee0a5054d2c83e75e51d6c4')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.store_revocation_with_tx_v1(uuid,bytea,bytea)') AND proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='1bfd0f99c35e3533e0a9c5157dddbd47')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_management.read_consumed_operation_v1(uuid,text,text,uuid,text)') AND proowner='persona_r37c_management_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='0d3758fa41f9e5dcce370c710849b42a')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_management.read_pending_operation_v1(uuid,text,text)') AND proowner='persona_r37c_management_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='5f10c9a6c16591721de93e443b5204f7')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_management.read_current_root_v1(text,text)') AND proowner='persona_r37c_management_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='9a682b3993a6e83e91c66cfd79b41b4b')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.read_storage_evidence_v1(text,uuid)') AND proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='d410ee7d477ad6b40914bf14676ded23')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.require_storage_fresh_v1(text,uuid)') AND proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='b835bf57c3b66244ef61904b18fb90b1')
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_keys.decode_body(bytea,text,integer)') AND proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT prosecdef AND md5(prosrc)='f1d8244fb577083920025ef9044df0d1')
 OR NOT EXISTS(SELECT 1 FROM pg_proc p JOIN pg_trigger t ON t.tgfoid=p.oid JOIN pg_constraint c ON c.oid=t.tgconstraint WHERE p.oid=to_regprocedure('persona_r37c_keys.check_authorization_link()') AND p.proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT p.prosecdef AND md5(p.prosrc)='b823c6a12eef15627fcb6fad7d05decd' AND t.tgrelid='persona_r37c_keys.authorization_consumption'::regclass AND t.tgname='r37c_authorization_link' AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND c.conname=t.tgname AND c.connamespace='persona_r37c_keys'::regnamespace AND c.condeferrable AND c.condeferred)
 OR NOT EXISTS(SELECT 1 FROM pg_proc p JOIN pg_trigger t ON t.tgfoid=p.oid JOIN pg_constraint c ON c.oid=t.tgconstraint WHERE p.oid=to_regprocedure('persona_r37c_keys.check_revocation_link()') AND p.proowner='persona_r37c_key_storage_owner_v1'::regrole AND NOT p.prosecdef AND md5(p.prosrc)='6f69311a6d161453e974d9bbf65b9595' AND t.tgrelid='persona_r37c_keys.binding_revocation'::regclass AND t.tgname='r37c_revocation_link' AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND c.conname=t.tgname AND c.connamespace='persona_r37c_keys'::regnamespace AND c.condeferrable AND c.condeferred) THEN RAISE EXCEPTION 'R37C_CAP_BASELINE_DENIED'; END IF;
END $gate$;
CREATE ROLE r37c_enroll_cap_v1 NOLOGIN NOINHERIT NOSUPERUSER NOBYPASSRLS NOCREATEROLE NOCREATEDB NOREPLICATION;
CREATE ROLE r37c_revoke_cap_v1 NOLOGIN NOINHERIT NOSUPERUSER NOBYPASSRLS NOCREATEROLE NOCREATEDB NOREPLICATION;
-- Fixed current-backend boolean observation only; no caller-supplied PID, no table or mutation capability.
CREATE ROLE r37c_tls_observer_v1 NOLOGIN INHERIT NOSUPERUSER NOBYPASSRLS NOCREATEROLE NOCREATEDB NOREPLICATION;
GRANT pg_read_all_stats TO r37c_tls_observer_v1 WITH INHERIT TRUE, SET FALSE, ADMIN FALSE;
GRANT USAGE ON SCHEMA persona_r37c_management TO r37c_tls_observer_v1;
CREATE FUNCTION persona_r37c_management.observe_self_tls_v2() RETURNS boolean LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $tls$
 SELECT EXISTS(SELECT 1 FROM pg_catalog.pg_stat_get_activity(pg_catalog.pg_backend_pid()) AS s WHERE s.ssl IS TRUE)
$tls$;
REVOKE ALL ON FUNCTION persona_r37c_management.observe_self_tls_v2() FROM PUBLIC,anon,authenticated,service_role;
ALTER FUNCTION persona_r37c_management.observe_self_tls_v2() OWNER TO r37c_tls_observer_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_management.observe_self_tls_v2() TO persona_r37c_management_owner_v1;
SET LOCAL ROLE persona_r37c_management_owner_v1;
CREATE FUNCTION persona_r37c_management.cap_assert_v1(k text) RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE cap text; BEGIN
 cap:=CASE k WHEN 'enroll' THEN 'r37c_enroll_cap_v1' WHEN 'revoke' THEN 'r37c_revoke_cap_v1' ELSE NULL END;
 IF cap IS NULL OR current_user<>'persona_r37c_management_owner_v1' OR current_setting('role') IS DISTINCT FROM cap OR current_setting('transaction_isolation')<>'read committed' OR persona_r37c_management.observe_self_tls_v2() IS DISTINCT FROM true OR NOT EXISTS(SELECT 1 FROM pg_roles l JOIN pg_auth_members m ON m.member=l.oid JOIN pg_roles e ON e.oid=m.roleid WHERE l.rolname=session_user AND l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND e.rolname=cap AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND m.set_option AND NOT m.inherit_option AND NOT m.admin_option AND (SELECT count(*) FROM pg_auth_members x WHERE x.member=l.oid)=1 AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid)) THEN RAISE EXCEPTION 'R37C_CAP_SESSION_DENIED' USING ERRCODE='42501'; END IF;
END $f$;
CREATE FUNCTION persona_r37c_management.cap_lock_v1(k text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 PERFORM persona_r37c_management.cap_assert_v1(k); PERFORM pg_advisory_xact_lock(12400421002::bigint); RETURN true;
END $f$;
CREATE FUNCTION persona_r37c_management.cap_pending_v1(k text,ref uuid,dep text,manifest text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v jsonb; BEGIN PERFORM persona_r37c_management.cap_assert_v1(k); v:=persona_r37c_management.read_pending_operation_v1(ref,dep,manifest); IF v->>'kind' IS DISTINCT FROM k THEN RAISE EXCEPTION 'R37C_CAP_KIND_DENIED' USING ERRCODE='42501'; END IF; RETURN v; END $f$;
CREATE FUNCTION persona_r37c_management.cap_consumed_v1(k text,ref uuid,dep text,manifest text,auth uuid,digest text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE v jsonb; BEGIN PERFORM persona_r37c_management.cap_assert_v1(k); v:=persona_r37c_management.read_consumed_operation_v1(ref,dep,manifest,auth,digest); IF v->>'kind' IS DISTINCT FROM k THEN RAISE EXCEPTION 'R37C_CAP_KIND_DENIED' USING ERRCODE='42501'; END IF; RETURN v; END $f$;
CREATE FUNCTION persona_r37c_management.cap_root_v1(k text,dep text,manifest text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN PERFORM persona_r37c_management.cap_assert_v1(k); RETURN persona_r37c_management.read_current_root_v1(dep,manifest); END $f$;
REVOKE ALL ON FUNCTION persona_r37c_management.cap_assert_v1(text),persona_r37c_management.cap_lock_v1(text),persona_r37c_management.cap_pending_v1(text,uuid,text,text),persona_r37c_management.cap_consumed_v1(text,uuid,text,text,uuid,text),persona_r37c_management.cap_root_v1(text,text,text) FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA persona_r37c_management TO r37c_enroll_cap_v1,r37c_revoke_cap_v1,persona_r37c_key_storage_owner_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_management.cap_lock_v1(text),persona_r37c_management.cap_pending_v1(text,uuid,text,text),persona_r37c_management.cap_consumed_v1(text,uuid,text,text,uuid,text),persona_r37c_management.cap_root_v1(text,text,text) TO r37c_enroll_cap_v1,r37c_revoke_cap_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_management.cap_assert_v1(text),persona_r37c_management.cap_pending_v1(text,uuid,text,text),persona_r37c_management.cap_consumed_v1(text,uuid,text,text,uuid,text),persona_r37c_management.cap_root_v1(text,text,text) TO persona_r37c_key_storage_owner_v1;
RESET ROLE;
SET LOCAL ROLE persona_r37c_key_storage_owner_v1;
CREATE FUNCTION persona_r37c_keys.cap_enroll_v1(ref uuid,dep text,manifest text,raw bytea,sig bytea,proof bytea,proof_sig bytea,pub text) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE o jsonb; r jsonb; b jsonb; v uuid; auth uuid; e jsonb; BEGIN
 PERFORM persona_r37c_management.cap_assert_v1('enroll');
 o:=persona_r37c_management.cap_pending_v1('enroll',ref,dep,manifest); r:=persona_r37c_management.cap_root_v1('enroll',dep,manifest);
 b:=persona_r37c_keys.decode_body(raw,'persona-r37c-key-enrollment-v1',18); e:=o->'expected';
 IF b IS DISTINCT FROM jsonb_build_array('persona-r37c-key-enrollment-v1',e->'deployment',e->'key_binding_id',e->'signing_key_id',e->'spki_sha256',e->'purpose',e->'role_code',e->'binding_id',e->'civilization_id',e->'persona_user_id',e->'valid_from_epoch',e->'valid_until_epoch',e->'enrollment_id',e->'management_operation_id',r->'root_version',r->'root_fingerprint',b->16,b->17) OR e->>'management_operation_id' IS DISTINCT FROM ref::text THEN RAISE EXCEPTION 'R37C_CAP_SCOPE_DENIED' USING ERRCODE='42501'; END IF;
 auth:=(e->>'enrollment_id')::uuid;
 v:=persona_r37c_keys.store_enrollment_with_tx_v1(ref,raw,sig,proof,proof_sig,pub);
 IF v IS DISTINCT FROM (e->>'key_binding_id')::uuid OR persona_r37c_management.cap_consumed_v1('enroll',ref,dep,manifest,auth,encode(sha256(raw||sig),'hex')) IS DISTINCT FROM o THEN RAISE EXCEPTION 'R37C_CAP_READBACK_DENIED' USING ERRCODE='42501'; END IF;
 SET CONSTRAINTS persona_r37c_keys.r37c_authorization_link, persona_r37c_keys.r37c_revocation_link IMMEDIATE;
 PERFORM persona_r37c_keys.require_storage_fresh_v1('enroll',auth); RETURN v;
END $f$;
CREATE FUNCTION persona_r37c_keys.cap_revoke_v1(ref uuid,dep text,manifest text,raw bytea,sig bytea) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE o jsonb; r jsonb; b jsonb; v uuid; auth uuid; e jsonb; BEGIN
 PERFORM persona_r37c_management.cap_assert_v1('revoke');
 o:=persona_r37c_management.cap_pending_v1('revoke',ref,dep,manifest); r:=persona_r37c_management.cap_root_v1('revoke',dep,manifest);
 b:=persona_r37c_keys.decode_body(raw,'persona-r37c-key-revocation-v1',18); e:=o->'expected';
 IF b IS DISTINCT FROM jsonb_build_array('persona-r37c-key-revocation-v1',e->'deployment',e->'key_binding_id',e->'signing_key_id',e->'spki_sha256',e->'purpose',e->'role_code',e->'binding_id',e->'civilization_id',e->'persona_user_id',e->'enrollment_evidence_sha256',e->'revocation_id',e->'management_operation_id',e->'reason',r->'root_version',r->'root_fingerprint',b->16,b->17) OR e->>'management_operation_id' IS DISTINCT FROM ref::text THEN RAISE EXCEPTION 'R37C_CAP_SCOPE_DENIED' USING ERRCODE='42501'; END IF;
 auth:=(e->>'revocation_id')::uuid;
 v:=persona_r37c_keys.store_revocation_with_tx_v1(ref,raw,sig);
 IF v IS DISTINCT FROM (e->>'key_binding_id')::uuid OR persona_r37c_management.cap_consumed_v1('revoke',ref,dep,manifest,auth,encode(sha256(raw||sig),'hex')) IS DISTINCT FROM o THEN RAISE EXCEPTION 'R37C_CAP_READBACK_DENIED' USING ERRCODE='42501'; END IF;
 SET CONSTRAINTS persona_r37c_keys.r37c_authorization_link, persona_r37c_keys.r37c_revocation_link IMMEDIATE;
 PERFORM persona_r37c_keys.require_storage_fresh_v1('revoke',auth); RETURN v;
END $f$;
CREATE FUNCTION persona_r37c_keys.cap_evidence_v1(k text,auth uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 PERFORM persona_r37c_management.cap_assert_v1(k);
 IF NOT EXISTS(SELECT 1 FROM persona_r37c_keys.authorization_tx_witness w JOIN persona_r37c_keys.authorization_consumption a USING(authorization_id) WHERE w.authorization_id=auth AND w.transaction_id=pg_current_xact_id() AND w.backend_pid=pg_backend_pid() AND a.operation=upper(k)) THEN RAISE EXCEPTION 'R37C_CAP_WITNESS_DENIED' USING ERRCODE='42501'; END IF;
 RETURN persona_r37c_keys.read_storage_evidence_v1(k,auth);
END $f$;
CREATE FUNCTION persona_r37c_keys.cap_fresh_v1(k text,auth uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$ BEGIN
 PERFORM persona_r37c_management.cap_assert_v1(k);
 IF NOT EXISTS(SELECT 1 FROM persona_r37c_keys.authorization_tx_witness w JOIN persona_r37c_keys.authorization_consumption a USING(authorization_id) WHERE w.authorization_id=auth AND w.transaction_id=pg_current_xact_id() AND w.backend_pid=pg_backend_pid() AND a.operation=upper(k)) THEN RAISE EXCEPTION 'R37C_CAP_WITNESS_DENIED' USING ERRCODE='42501'; END IF;
 RETURN persona_r37c_keys.require_storage_fresh_v1(k,auth);
END $f$;
REVOKE ALL ON FUNCTION persona_r37c_keys.cap_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text),persona_r37c_keys.cap_revoke_v1(uuid,text,text,bytea,bytea),persona_r37c_keys.cap_evidence_v1(text,uuid),persona_r37c_keys.cap_fresh_v1(text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA persona_r37c_keys TO r37c_enroll_cap_v1,r37c_revoke_cap_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_keys.cap_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text) TO r37c_enroll_cap_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_keys.cap_revoke_v1(uuid,text,text,bytea,bytea) TO r37c_revoke_cap_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_keys.cap_evidence_v1(text,uuid),persona_r37c_keys.cap_fresh_v1(text,uuid) TO r37c_enroll_cap_v1,r37c_revoke_cap_v1;
RESET ROLE;
DO $acl$ DECLARE r text; allowed oid[]; BEGIN
 FOREACH r IN ARRAY ARRAY['r37c_enroll_cap_v1','r37c_revoke_cap_v1'] LOOP
 allowed:=ARRAY['persona_r37c_management.cap_lock_v1(text)'::regprocedure::oid,'persona_r37c_management.cap_pending_v1(text,uuid,text,text)'::regprocedure::oid,'persona_r37c_management.cap_consumed_v1(text,uuid,text,text,uuid,text)'::regprocedure::oid,'persona_r37c_management.cap_root_v1(text,text,text)'::regprocedure::oid,'persona_r37c_keys.cap_evidence_v1(text,uuid)'::regprocedure::oid,'persona_r37c_keys.cap_fresh_v1(text,uuid)'::regprocedure::oid ,CASE WHEN r='r37c_enroll_cap_v1' THEN 'persona_r37c_keys.cap_enroll_v1(uuid,text,text,bytea,bytea,bytea,bytea,text)'::regprocedure::oid ELSE 'persona_r37c_keys.cap_revoke_v1(uuid,text,text,bytea,bytea)'::regprocedure::oid END];
 IF has_schema_privilege(r,'personaos','USAGE,CREATE') OR has_schema_privilege(r,'persona_r37c_management','CREATE') OR has_schema_privilege(r,'persona_r37c_keys','CREATE') OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace IN('persona_r37c_management'::regnamespace,'persona_r37c_keys'::regnamespace,'personaos'::regnamespace) AND c.relkind IN ('r','p','v','m','f','S') AND (CASE WHEN c.relkind='S' THEN has_sequence_privilege(r,c.oid,'USAGE,SELECT,UPDATE') ELSE has_table_privilege(r,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege(r,c.oid,'SELECT,INSERT,UPDATE,REFERENCES') END)) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace IN('persona_r37c_management'::regnamespace,'persona_r37c_keys'::regnamespace) AND NOT(p.oid=ANY(allowed)) AND has_function_privilege(r,p.oid,'EXECUTE')) OR EXISTS(SELECT 1 FROM unnest(allowed) AS u(oid) WHERE NOT has_function_privilege(r,u.oid,'EXECUTE')) THEN RAISE EXCEPTION 'R37C_CAP_ACL_DENIED'; END IF;
 END LOOP;
 IF EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.pronamespace IN('persona_r37c_management'::regnamespace,'persona_r37c_keys'::regnamespace) AND p.proname LIKE 'cap_%' AND (NOT p.prosecdef OR (a.grantee<>p.proowner AND (a.is_grantable OR a.grantee NOT IN('r37c_enroll_cap_v1'::regrole,'r37c_revoke_cap_v1'::regrole,'persona_r37c_key_storage_owner_v1'::regrole))))) THEN RAISE EXCEPTION 'R37C_CAP_ACL_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='r37c_tls_observer_v1' AND NOT rolcanlogin AND rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='r37c_tls_observer_v1'::regrole)
 OR (SELECT count(*) FROM pg_auth_members WHERE member='r37c_tls_observer_v1'::regrole)<>1
 OR NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE member='r37c_tls_observer_v1'::regrole AND roleid='pg_read_all_stats'::regrole AND inherit_option AND NOT set_option AND NOT admin_option)
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='persona_r37c_management.observe_self_tls_v2()'::regprocedure AND proowner='r37c_tls_observer_v1'::regrole AND prosecdef AND pronargs=0)
 OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='persona_r37c_management.observe_self_tls_v2()'::regprocedure AND a.grantee<>p.proowner AND (a.grantee<>'persona_r37c_management_owner_v1'::regrole OR a.is_grantable))
 OR NOT has_function_privilege('persona_r37c_management_owner_v1','persona_r37c_management.observe_self_tls_v2()','EXECUTE')
 OR EXISTS(SELECT 1 FROM unnest(ARRAY['r37c_enroll_cap_v1','r37c_revoke_cap_v1','persona_r37c_key_storage_owner_v1','persona_r37c_management_owner_v1']) AS u(role_name) WHERE pg_has_role(role_name,'pg_read_all_stats','MEMBER') OR pg_has_role(role_name,'r37c_tls_observer_v1','MEMBER')) THEN RAISE EXCEPTION 'R37C_CAP_TLS_OBSERVER_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
