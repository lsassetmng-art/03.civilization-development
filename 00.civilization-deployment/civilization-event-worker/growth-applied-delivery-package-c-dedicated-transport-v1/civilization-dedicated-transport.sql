-- R37C C dedicated trusted service transport. NOT production credential provisioning.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='30s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR session_user<>current_user OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('transaction_isolation')<>'read committed' OR current_setting('civilization.r37c_c_dedicated_transport_install_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_INSTALL_DENIED'; END IF;
 
 LOCK TABLE civilization_r37c_delivery.operation_receipt_v1 IN SHARE ROW EXCLUSIVE MODE;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='civilization_r37c_delivery_owner_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('civilization_r37c_delivery_owner_v1') OR roleid=to_regrole('civilization_r37c_delivery_owner_v1')) OR to_regrole('r37c_c_civ_peer_v1') IS NOT NULL OR to_regrole('r37c_c_civ_relay_v1') IS NOT NULL OR to_regprocedure('civilization_r37c_delivery.c_transport_lock_v1()') IS NOT NULL THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_BASELINE_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES ('civilization_r37c_delivery.exact_keys_v1(jsonb,text[])','4889ade4193d7f8cabeff05f9fc09e11'),
 ('civilization_r37c_delivery.pick_v1(jsonb,text[])','a5bba94604a58d4b406c15696cf71b46'),
 ('civilization_r37c_delivery.vector_v1(jsonb,text[])','26304f35b9fd3460459421b797e07e05'),
 ('civilization_r37c_delivery.row_digest_v1(text,jsonb)','8600cd964ba51ff72540b6c8b0b69390'),
 ('civilization_r37c_delivery.proof_body_v1(jsonb,text)','3611cb863c330384b60e3e4c3aed3974'),
 ('civilization_r37c_delivery.immutable_v1()','bd3dd6948c81bd215eb51ce5fbaa985d'),
 ('civilization_r37c_delivery.receipt_guard_v1()','08bed084b9c30cadf028c494429f1c7b'),
 ('civilization_r37c_delivery.record_stage_v1(jsonb)','7d25ae1966d8c0d570410430b31ea336'),
 ('civilization_r37c_delivery.read_slot_v1(text,text,uuid,text,uuid,text)','89485e4b7055ab231b5d70368906cb5d'),
 ('civilization_r37c_delivery.fence_lock_v1()','0c01d425c911e206baf5b7ec1427121d'),
 ('civilization_r37c_delivery.fence_proof_body_v1(jsonb,text)','814499372a6b204608f07475d62c770b'),
 ('civilization_r37c_delivery.advance_destination_fence_v1(jsonb)','7e2c6be14884f6490b42735814d33d6f'),
 ('civilization_r37c_delivery.prepare_destination_attempt_v1(text,jsonb,jsonb,jsonb)','6c96ffab4d760a0fc1a35444dbc24d81'),
 ('civilization_r37c_delivery.record_fenced_stage_v1(text,jsonb,jsonb)','7e794b4008222f41ad785843e8e88820'),
 ('civilization_r37c_delivery.close_unexecuted_stage_v1(text,jsonb,jsonb,jsonb)','303880c7db43a7942c6ffd90785beb12'),
 ('civilization_r37c_delivery.destination_receipt_fence_v1()','4817ad27df89afc4b7c5bcba4bbdfaf7'),
 ('civilization_r37c_delivery.destination_attempt_guard_v1()','fc4bcae168bfd1fa4dba9b09087010ec'),
 ('civilization_r37c_delivery.read_destination_fence_v1(text)','2944c6ec72cea8c2c5f6e62dd981c083'),
 ('civilization_r37c_delivery.read_destination_attempt_v1(uuid)','93a86cdc7c84ee9ce17f296104fadbf6')) AS x(sig,body) WHERE NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(x.sig) AND p.proowner=to_regrole('civilization_r37c_delivery_owner_v1') AND NOT p.prosecdef AND md5(p.prosrc)=x.body)) OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('civilization_auth.a_observe_tls_v1()') AND p.proowner=to_regrole('r37c_a_civ_tls_observer_v1') AND p.prosecdef AND md5(p.prosrc)='96c5737d5a2a27699670179d7ba6f342') OR EXISTS(SELECT 1 FROM (VALUES ('civilization_auth.lock_persona_binding_subject_v1(text)','f19d95779ba047890bae69273d2c6048'),('civilization_auth.resolve_persona_binding_v1(text,uuid)','91eb47edfc349028ab08cffac4610d18'),('civilization_auth.revoke_own_persona_binding_v1(text,uuid,uuid)','6c40b11ad84e0f22b8028607e1570fe2')) x(sig,body) WHERE NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(x.sig) AND p.proowner=to_regrole('civilization_auth_owner') AND NOT p.prosecdef AND md5(p.prosrc)=x.body)) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('civilization_r37c_delivery.operation_receipt_v1') AND t.tgname='receipt_guard' AND t.tgfoid=to_regprocedure('civilization_r37c_delivery.receipt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('civilization_r37c_delivery.destination_attempt_v1') AND t.tgname='destination_attempt_guard' AND t.tgfoid=to_regprocedure('civilization_r37c_delivery.destination_attempt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_TRIGGER_DRIFT'; END IF;
END $gate$;
CREATE ROLE r37c_c_civ_peer_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE r37c_c_civ_relay_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
GRANT USAGE ON SCHEMA civilization_auth TO civilization_r37c_delivery_owner_v1;
GRANT EXECUTE ON FUNCTION civilization_auth.a_observe_tls_v1() TO civilization_r37c_delivery_owner_v1;
GRANT USAGE ON SCHEMA civilization_auth TO civilization_r37c_delivery_owner_v1;
SET LOCAL ROLE civilization_auth_owner;
CREATE FUNCTION civilization_auth.c_transport_actor_bridge_v1(ref text,m jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $b$
DECLARE s record; b uuid; BEGIN
 IF current_user<>'civilization_auth_owner' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_AUTH_OWNER_DENIED'; END IF;
 IF jsonb_typeof(m) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(m))<>5 OR NOT(m ?& ARRAY['binding_id','civilization_id','persona_user_id','civilization_session_id','persona_session_id']) OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.lock_persona_binding_subject_v1(text)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='f19d95779ba047890bae69273d2c6048') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.resolve_persona_binding_v1(text,uuid)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='91eb47edfc349028ab08cffac4610d18') THEN RAISE EXCEPTION 'R37C_A_CIV_ACTOR_DENIED' USING ERRCODE='42501'; END IF;
 SELECT * INTO STRICT s FROM civilization_auth.lock_persona_binding_subject_v1(ref);
 b:=civilization_auth.resolve_persona_binding_v1(ref,(m->>'persona_user_id')::uuid);
 IF b IS DISTINCT FROM (m->>'binding_id')::uuid OR s.cid IS DISTINCT FROM m->>'civilization_id' OR s.sid IS DISTINCT FROM (m->>'civilization_session_id')::uuid THEN RAISE EXCEPTION 'R37C_A_CIV_ACTOR_DENIED' USING ERRCODE='42501'; END IF;
 -- Persona session is verified in Persona DB, not by Civ. Return exact requested identity only after independent Civ checks.
 RETURN jsonb_build_object('binding_id',b,'civilization_id',s.cid,'persona_user_id',(m->>'persona_user_id')::uuid,'civilization_session_id',s.sid,'persona_session_id',(m->>'persona_session_id')::uuid);
END $b$;
REVOKE ALL ON FUNCTION civilization_auth.c_transport_actor_bridge_v1(text,jsonb) FROM PUBLIC,civilization_auth_runtime;
GRANT EXECUTE ON FUNCTION civilization_auth.c_transport_actor_bridge_v1(text,jsonb) TO civilization_r37c_delivery_owner_v1;
CREATE FUNCTION civilization_auth.c_transport_target_bridge_v1(m jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $b$
DECLARE a uuid; b uuid; BEGIN
 IF current_user<>'civilization_auth_owner' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_AUTH_OWNER_DENIED'; END IF;
 IF jsonb_typeof(m) IS DISTINCT FROM 'object' OR (SELECT count(*) FROM jsonb_object_keys(m))<>3 OR NOT(m ?& ARRAY['binding_id','civilization_id','persona_user_id']) OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('civilization_auth.revoke_own_persona_binding_v1(text,uuid,uuid)') AND proowner=current_user::regrole AND NOT prosecdef AND md5(prosrc)='6c40b11ad84e0f22b8028607e1570fe2') THEN RAISE EXCEPTION 'R37C_A_CIV_TARGET_DENIED' USING ERRCODE='42501'; END IF;
 SELECT x.account_id INTO a FROM civilization_auth.account x JOIN civilization_auth.persona_identity_binding y ON y.account_id=x.account_id WHERE y.binding_id=(m->>'binding_id')::uuid AND y.civilization_id=m->>'civilization_id' AND y.persona_user_id=(m->>'persona_user_id')::uuid AND x.account_status='active' FOR NO KEY UPDATE OF x;
 IF NOT FOUND THEN RAISE EXCEPTION 'R37C_A_CIV_TARGET_DENIED' USING ERRCODE='42501'; END IF;
 SELECT y.binding_id INTO b FROM civilization_auth.persona_identity_binding y WHERE y.account_id=a AND y.binding_id=(m->>'binding_id')::uuid AND y.civilization_id=m->>'civilization_id' AND y.persona_user_id=(m->>'persona_user_id')::uuid AND NOT EXISTS(SELECT 1 FROM civilization_auth.persona_identity_binding_revocation r WHERE r.binding_id=y.binding_id);
 IF b IS NULL THEN RAISE EXCEPTION 'R37C_A_CIV_TARGET_DENIED' USING ERRCODE='42501'; END IF;
 RETURN jsonb_build_object('binding_id',b,'civilization_id',m->>'civilization_id','persona_user_id',(m->>'persona_user_id')::uuid);
END $b$;
REVOKE ALL ON FUNCTION civilization_auth.c_transport_target_bridge_v1(jsonb) FROM PUBLIC,civilization_auth_runtime;
GRANT EXECUTE ON FUNCTION civilization_auth.c_transport_target_bridge_v1(jsonb) TO civilization_r37c_delivery_owner_v1;
RESET ROLE;
SET LOCAL ROLE civilization_r37c_delivery_owner_v1;
CREATE FUNCTION civilization_r37c_delivery.c_transport_guard_v1(allowed text[]) RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN
 IF current_user<>'civilization_r37c_delivery_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR NOT coalesce(current_setting('role',true)=ANY(allowed),false) OR civilization_auth.a_observe_tls_v1() IS DISTINCT FROM true OR NOT EXISTS(SELECT 1 FROM pg_roles l JOIN pg_auth_members m ON m.member=l.oid JOIN pg_roles e ON e.oid=m.roleid WHERE l.rolname=session_user AND l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND e.rolname=current_setting('role',true) AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND m.set_option AND NOT m.inherit_option AND NOT m.admin_option AND (SELECT count(*) FROM pg_auth_members x WHERE x.member=l.oid)=1 AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid OR x.member=to_regrole('civilization_r37c_delivery_owner_v1') OR x.roleid=to_regrole('civilization_r37c_delivery_owner_v1'))) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_SESSION_DENIED' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES ('civilization_r37c_delivery.exact_keys_v1(jsonb,text[])','4889ade4193d7f8cabeff05f9fc09e11'),
 ('civilization_r37c_delivery.pick_v1(jsonb,text[])','a5bba94604a58d4b406c15696cf71b46'),
 ('civilization_r37c_delivery.vector_v1(jsonb,text[])','26304f35b9fd3460459421b797e07e05'),
 ('civilization_r37c_delivery.row_digest_v1(text,jsonb)','8600cd964ba51ff72540b6c8b0b69390'),
 ('civilization_r37c_delivery.proof_body_v1(jsonb,text)','3611cb863c330384b60e3e4c3aed3974'),
 ('civilization_r37c_delivery.immutable_v1()','bd3dd6948c81bd215eb51ce5fbaa985d'),
 ('civilization_r37c_delivery.receipt_guard_v1()','08bed084b9c30cadf028c494429f1c7b'),
 ('civilization_r37c_delivery.record_stage_v1(jsonb)','7d25ae1966d8c0d570410430b31ea336'),
 ('civilization_r37c_delivery.read_slot_v1(text,text,uuid,text,uuid,text)','89485e4b7055ab231b5d70368906cb5d'),
 ('civilization_r37c_delivery.fence_lock_v1()','0c01d425c911e206baf5b7ec1427121d'),
 ('civilization_r37c_delivery.fence_proof_body_v1(jsonb,text)','814499372a6b204608f07475d62c770b'),
 ('civilization_r37c_delivery.advance_destination_fence_v1(jsonb)','7e2c6be14884f6490b42735814d33d6f'),
 ('civilization_r37c_delivery.prepare_destination_attempt_v1(text,jsonb,jsonb,jsonb)','6c96ffab4d760a0fc1a35444dbc24d81'),
 ('civilization_r37c_delivery.record_fenced_stage_v1(text,jsonb,jsonb)','7e794b4008222f41ad785843e8e88820'),
 ('civilization_r37c_delivery.close_unexecuted_stage_v1(text,jsonb,jsonb,jsonb)','303880c7db43a7942c6ffd90785beb12'),
 ('civilization_r37c_delivery.destination_receipt_fence_v1()','4817ad27df89afc4b7c5bcba4bbdfaf7'),
 ('civilization_r37c_delivery.destination_attempt_guard_v1()','fc4bcae168bfd1fa4dba9b09087010ec'),
 ('civilization_r37c_delivery.read_destination_fence_v1(text)','2944c6ec72cea8c2c5f6e62dd981c083'),
 ('civilization_r37c_delivery.read_destination_attempt_v1(uuid)','93a86cdc7c84ee9ce17f296104fadbf6')) AS x(sig,body) WHERE NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(x.sig) AND p.proowner=to_regrole('civilization_r37c_delivery_owner_v1') AND NOT p.prosecdef AND md5(p.prosrc)=x.body)) OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('civilization_auth.a_observe_tls_v1()') AND p.proowner=to_regrole('r37c_a_civ_tls_observer_v1') AND p.prosecdef AND md5(p.prosrc)='96c5737d5a2a27699670179d7ba6f342') OR EXISTS(SELECT 1 FROM (VALUES ('civilization_auth.lock_persona_binding_subject_v1(text)','f19d95779ba047890bae69273d2c6048'),('civilization_auth.resolve_persona_binding_v1(text,uuid)','91eb47edfc349028ab08cffac4610d18'),('civilization_auth.revoke_own_persona_binding_v1(text,uuid,uuid)','6c40b11ad84e0f22b8028607e1570fe2')) x(sig,body) WHERE NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(x.sig) AND p.proowner=to_regrole('civilization_auth_owner') AND NOT p.prosecdef AND md5(p.prosrc)=x.body)) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('civilization_r37c_delivery.operation_receipt_v1') AND t.tgname='receipt_guard' AND t.tgfoid=to_regprocedure('civilization_r37c_delivery.receipt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('civilization_r37c_delivery.destination_attempt_v1') AND t.tgname='destination_attempt_guard' AND t.tgfoid=to_regprocedure('civilization_r37c_delivery.destination_attempt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid=to_regclass('civilization_r37c_delivery.operation_receipt_v1') AND t.tgname='c_transport_receipt_guard' AND t.tgfoid=to_regprocedure('civilization_r37c_delivery.c_commit_receipt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND p.prosecdef AND p.proowner=to_regrole('civilization_r37c_delivery_owner_v1') AND md5(p.prosrc)='08bed084b9c30cadf028c494429f1c7b') OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid=to_regclass('civilization_r37c_delivery.destination_attempt_v1') AND t.tgname='c_transport_destination_attempt_guard' AND t.tgfoid=to_regprocedure('civilization_r37c_delivery.c_commit_destination_attempt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND p.prosecdef AND p.proowner=to_regrole('civilization_r37c_delivery_owner_v1') AND md5(p.prosrc)='fc4bcae168bfd1fa4dba9b09087010ec') THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_TRIGGER_DRIFT'; END IF;
END$new$;
REVOKE ALL ON FUNCTION civilization_r37c_delivery.c_transport_guard_v1(text[]) FROM PUBLIC;
CREATE FUNCTION civilization_r37c_delivery.c_transport_lock_v1() RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM civilization_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_civ_peer_v1','r37c_c_civ_relay_v1']::text[]); PERFORM civilization_r37c_delivery.fence_lock_v1(); RETURN true; END$new$;
REVOKE ALL ON FUNCTION civilization_r37c_delivery.c_transport_lock_v1() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_r37c_delivery.c_transport_lock_v1() TO r37c_c_civ_peer_v1,r37c_c_civ_relay_v1;
CREATE FUNCTION civilization_r37c_delivery.c_transport_fence_v1(dep text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM civilization_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_civ_peer_v1','r37c_c_civ_relay_v1']::text[]); RETURN civilization_r37c_delivery.read_destination_fence_v1(dep); END$new$;
REVOKE ALL ON FUNCTION civilization_r37c_delivery.c_transport_fence_v1(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_r37c_delivery.c_transport_fence_v1(text) TO r37c_c_civ_peer_v1,r37c_c_civ_relay_v1;
CREATE FUNCTION civilization_r37c_delivery.c_transport_attempt_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM civilization_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_civ_peer_v1','r37c_c_civ_relay_v1']::text[]); RETURN civilization_r37c_delivery.read_destination_attempt_v1(id); END$new$;
REVOKE ALL ON FUNCTION civilization_r37c_delivery.c_transport_attempt_v1(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_r37c_delivery.c_transport_attempt_v1(uuid) TO r37c_c_civ_peer_v1,r37c_c_civ_relay_v1;
CREATE FUNCTION civilization_r37c_delivery.c_transport_slot_v1(k text,dep text,id uuid,w text,e uuid,wire text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM civilization_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_civ_peer_v1','r37c_c_civ_relay_v1']::text[]); RETURN civilization_r37c_delivery.read_slot_v1(k,dep,id,w,e,wire); END$new$;
REVOKE ALL ON FUNCTION civilization_r37c_delivery.c_transport_slot_v1(text,text,uuid,text,uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_r37c_delivery.c_transport_slot_v1(text,text,uuid,text,uuid,text) TO r37c_c_civ_peer_v1,r37c_c_civ_relay_v1;
CREATE FUNCTION civilization_r37c_delivery.c_transport_actor_v1(ref text,m jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM civilization_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_civ_peer_v1','r37c_c_civ_relay_v1']::text[]); RETURN civilization_auth.c_transport_actor_bridge_v1(ref,m); END$new$;
REVOKE ALL ON FUNCTION civilization_r37c_delivery.c_transport_actor_v1(text,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_r37c_delivery.c_transport_actor_v1(text,jsonb) TO r37c_c_civ_peer_v1,r37c_c_civ_relay_v1;
CREATE FUNCTION civilization_r37c_delivery.c_transport_target_v1(m jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM civilization_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_civ_peer_v1','r37c_c_civ_relay_v1']::text[]); RETURN civilization_auth.c_transport_target_bridge_v1(m); END$new$;
REVOKE ALL ON FUNCTION civilization_r37c_delivery.c_transport_target_v1(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_r37c_delivery.c_transport_target_v1(jsonb) TO r37c_c_civ_peer_v1,r37c_c_civ_relay_v1;
CREATE FUNCTION civilization_r37c_delivery.c_transport_write_v1(raw text,q jsonb,p jsonb,dispatch_sha text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$DECLARE result jsonb; id uuid;  BEGIN PERFORM civilization_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_civ_relay_v1']::text[]);
 PERFORM civilization_r37c_delivery.fence_lock_v1();
 id:=(q->'selector'->>'operation_id')::uuid;
 IF id IS NULL OR dispatch_sha IS NULL OR dispatch_sha !~ '^[0-9a-f]{64}$' OR p->>'signed_sha256' IS DISTINCT FROM dispatch_sha THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_DISPATCH_DENIED'; END IF;
 
 result:=civilization_r37c_delivery.record_fenced_stage_v1(raw,q,p);
 SET CONSTRAINTS civilization_r37c_delivery.receipt_guard, civilization_r37c_delivery.destination_attempt_guard IMMEDIATE;
 SET CONSTRAINTS civilization_r37c_delivery.receipt_guard, civilization_r37c_delivery.destination_attempt_guard DEFERRED;
 RETURN result; END$new$;
REVOKE ALL ON FUNCTION civilization_r37c_delivery.c_transport_write_v1(text,jsonb,jsonb,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION civilization_r37c_delivery.c_transport_write_v1(text,jsonb,jsonb,text) TO r37c_c_civ_relay_v1;
CREATE FUNCTION civilization_r37c_delivery.c_commit_receipt_guard_v1() RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$
DECLARE c jsonb:=NEW.command; b jsonb:=c->'proof'->'operation'->'body'; n bigint:=floor(extract(epoch FROM clock_timestamp()))::bigint; BEGIN
 IF current_user<>'civilization_r37c_delivery_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR (b->>'expires_at') IS NULL OR n>=(b->>'expires_at')::bigint OR NEW.writer_xid IS DISTINCT FROM pg_current_xact_id() OR NEW.operation_id IS DISTINCT FROM (b->>'operation_id')::uuid OR NEW.intent_id IS DISTINCT FROM (b->>'intent_id')::uuid OR NEW.stage IS DISTINCT FROM b->>'stage' OR NEW.operation_sha256 IS DISTINCT FROM c->'proof'->'operation'->>'signed_sha256' OR NEW.manifest_sha256 IS DISTINCT FROM c->>'manifest_sha256' THEN RAISE EXCEPTION 'R37C_C_RECEIPT_DENIED'; END IF;
 
 IF EXISTS(SELECT 1 FROM civilization_r37c_delivery.operation_receipt_v1 x WHERE x.operation_id<>NEW.operation_id AND (x.operation_id=NEW.grant_id OR x.grant_id=NEW.operation_id)) THEN RAISE EXCEPTION 'R37C_C_AUTHORITY_REUSE'; END IF;
 CASE NEW.stage WHEN 'write_source_receipt' THEN IF NOT EXISTS(SELECT 1 FROM civilization_r37c_delivery.source_receipt_v1 x WHERE x.operation_id=NEW.operation_id AND x.intent_id=NEW.intent_id) THEN RAISE EXCEPTION 'R37C_C_ORPHAN_RECEIPT'; END IF;
WHEN 'attest_source_receipt' THEN IF NOT EXISTS(SELECT 1 FROM civilization_r37c_delivery.source_attestation_v1 x WHERE x.operation_id=NEW.operation_id AND x.intent_id=NEW.intent_id) THEN RAISE EXCEPTION 'R37C_C_ORPHAN_RECEIPT'; END IF; ELSE RAISE EXCEPTION 'R37C_C_STAGE_DENIED'; END CASE;
 RETURN NULL;
END $new$;
REVOKE ALL ON FUNCTION civilization_r37c_delivery.c_commit_receipt_guard_v1() FROM PUBLIC;
CREATE FUNCTION civilization_r37c_delivery.c_commit_destination_attempt_guard_v1() RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$
DECLARE r civilization_r37c_delivery.operation_receipt_v1%ROWTYPE; BEGIN
 PERFORM civilization_r37c_delivery.fence_lock_v1(); SELECT * INTO r FROM civilization_r37c_delivery.operation_receipt_v1 x WHERE x.operation_id=NEW.operation_id;
 IF NEW.writer_xid<>pg_current_xact_id() OR (NEW.state='executed' AND (r.operation_id IS NULL OR r.writer_xid<>NEW.writer_xid OR r.intent_id IS DISTINCT FROM NEW.intent_id OR r.stage IS DISTINCT FROM NEW.stage OR NEW.command_jsonb_sha256 IS DISTINCT FROM encode(sha256(convert_to(r.command::text,'UTF8')),'hex'))) OR (NEW.state='nonexecution' AND r.operation_id IS NOT NULL) THEN RAISE EXCEPTION 'R37C_C_ATTEMPT_ORPHAN'; END IF;
 IF NEW.state='executed' THEN
  IF floor(extract(epoch FROM clock_timestamp()))::bigint>=(NEW.permit->'body'->>'expires_at')::bigint OR NOT EXISTS(SELECT 1 FROM civilization_r37c_delivery.destination_fence_event_v1 x WHERE x.deployment=NEW.deployment AND x.enabled AND x.fence_sha256=NEW.permit->'body'->>'fence_sha256' AND NOT EXISTS(SELECT 1 FROM civilization_r37c_delivery.destination_fence_event_v1 y WHERE y.deployment=x.deployment AND y.revision>x.revision)) THEN RAISE EXCEPTION 'R37C_C_ATTEMPT_EXPIRED_OR_STOPPED'; END IF;
 ELSE
  IF floor(extract(epoch FROM clock_timestamp()))::bigint>=(NEW.closure->'body'->>'expires_at')::bigint OR EXISTS(SELECT 1 FROM civilization_r37c_delivery.operation_receipt_v1 x WHERE x.intent_id=NEW.intent_id AND x.stage=NEW.stage) THEN RAISE EXCEPTION 'R37C_C_CLOSURE_EXPIRED_OR_EXECUTED'; END IF;
 END IF;
 RETURN NULL;
END $new$;
REVOKE ALL ON FUNCTION civilization_r37c_delivery.c_commit_destination_attempt_guard_v1() FROM PUBLIC;
CREATE CONSTRAINT TRIGGER c_transport_receipt_guard AFTER INSERT ON civilization_r37c_delivery.operation_receipt_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION civilization_r37c_delivery.c_commit_receipt_guard_v1();
CREATE CONSTRAINT TRIGGER c_transport_destination_attempt_guard AFTER INSERT ON civilization_r37c_delivery.destination_attempt_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION civilization_r37c_delivery.c_commit_destination_attempt_guard_v1();
GRANT USAGE ON SCHEMA civilization_r37c_delivery TO r37c_c_civ_peer_v1;
GRANT USAGE ON SCHEMA civilization_r37c_delivery TO r37c_c_civ_relay_v1;
RESET ROLE;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE member='r37c_c_civ_peer_v1'::regrole OR roleid='r37c_c_civ_peer_v1'::regrole) OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='civilization_r37c_delivery'::regnamespace AND c.relkind='r' AND (has_table_privilege('r37c_c_civ_peer_v1',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege('r37c_c_civ_peer_v1',c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='civilization_r37c_delivery'::regnamespace AND has_function_privilege('r37c_c_civ_peer_v1',p.oid,'EXECUTE') IS DISTINCT FROM (p.oid IN('civilization_r37c_delivery.c_transport_lock_v1()'::regprocedure,'civilization_r37c_delivery.c_transport_fence_v1(text)'::regprocedure,'civilization_r37c_delivery.c_transport_attempt_v1(uuid)'::regprocedure,'civilization_r37c_delivery.c_transport_slot_v1(text,text,uuid,text,uuid,text)'::regprocedure,'civilization_r37c_delivery.c_transport_actor_v1(text,jsonb)'::regprocedure,'civilization_r37c_delivery.c_transport_target_v1(jsonb)'::regprocedure))) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_ACL_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE member='r37c_c_civ_relay_v1'::regrole OR roleid='r37c_c_civ_relay_v1'::regrole) OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='civilization_r37c_delivery'::regnamespace AND c.relkind='r' AND (has_table_privilege('r37c_c_civ_relay_v1',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege('r37c_c_civ_relay_v1',c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='civilization_r37c_delivery'::regnamespace AND has_function_privilege('r37c_c_civ_relay_v1',p.oid,'EXECUTE') IS DISTINCT FROM (p.oid IN('civilization_r37c_delivery.c_transport_lock_v1()'::regprocedure,'civilization_r37c_delivery.c_transport_fence_v1(text)'::regprocedure,'civilization_r37c_delivery.c_transport_attempt_v1(uuid)'::regprocedure,'civilization_r37c_delivery.c_transport_slot_v1(text,text,uuid,text,uuid,text)'::regprocedure,'civilization_r37c_delivery.c_transport_actor_v1(text,jsonb)'::regprocedure,'civilization_r37c_delivery.c_transport_target_v1(jsonb)'::regprocedure,'civilization_r37c_delivery.c_transport_write_v1(text,jsonb,jsonb,text)'::regprocedure))) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
