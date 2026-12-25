-- R37C C dedicated trusted service transport. NOT production credential provisioning.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='30s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR session_user<>current_user OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('transaction_isolation')<>'read committed' OR current_setting('persona.r37c_c_dedicated_transport_install_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 LOCK TABLE persona_r37c_delivery.operation_receipt_v1 IN SHARE ROW EXCLUSIVE MODE;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='persona_r37c_delivery_owner_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('persona_r37c_delivery_owner_v1') OR roleid=to_regrole('persona_r37c_delivery_owner_v1')) OR to_regrole('r37c_c_persona_issuer_v1') IS NOT NULL OR to_regrole('r37c_c_persona_dispatch_v1') IS NOT NULL OR to_regprocedure('persona_r37c_delivery.c_transport_lock_v1()') IS NOT NULL THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_BASELINE_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES ('persona_r37c_delivery.exact_keys_v1(jsonb,text[])','4889ade4193d7f8cabeff05f9fc09e11'),
 ('persona_r37c_delivery.pick_v1(jsonb,text[])','a5bba94604a58d4b406c15696cf71b46'),
 ('persona_r37c_delivery.vector_v1(jsonb,text[])','26304f35b9fd3460459421b797e07e05'),
 ('persona_r37c_delivery.row_digest_v1(text,jsonb)','4f23b47c70b117d4e38fb1809626cf8e'),
 ('persona_r37c_delivery.proof_body_v1(jsonb,text)','69b88fe2c795ed026fae5e4381e069c3'),
 ('persona_r37c_delivery.immutable_v1()','bd3dd6948c81bd215eb51ce5fbaa985d'),
 ('persona_r37c_delivery.receipt_guard_v1()','09aec25d5c5fadc063bbd2ae6282e658'),
 ('persona_r37c_delivery.record_stage_v1(jsonb)','0bd4dd03e71d27335edd1c17438e6db1'),
 ('persona_r37c_delivery.read_slot_v1(text,text,uuid,text,uuid,text)','b7a5c03a97e98d651b7d0b1ea1a45311'),
 ('persona_r37c_delivery.read_initial_history_v1(uuid)','dcb6754fc85cd5e7263f25af0f342dfb'),
 ('persona_r37c_delivery.fence_lock_v1()','d01d43c9cafa89d205079b6f4ecbeb35'),
 ('persona_r37c_delivery.fence_proof_body_v1(jsonb,text)','62ce65a1d6bc214a228cc51fec060d33'),
 ('persona_r37c_delivery.advance_destination_fence_v1(jsonb)','94d7a6656d75d427fd14e4565580883a'),
 ('persona_r37c_delivery.prepare_destination_attempt_v1(text,jsonb,jsonb,jsonb)','9f93ed3417de568892d3c362dde17f57'),
 ('persona_r37c_delivery.record_fenced_stage_v1(text,jsonb,jsonb)','5754c8c07ed9d96bfe82c36a7aedfa22'),
 ('persona_r37c_delivery.close_unexecuted_stage_v1(text,jsonb,jsonb,jsonb)','8b0164bdc09b36d5a4f47b1a124fa3ef'),
 ('persona_r37c_delivery.destination_receipt_fence_v1()','4a277fdb714ecb107ff86ed5b4bf68eb'),
 ('persona_r37c_delivery.destination_attempt_guard_v1()','80384da2d3f18d9070844caab3e598eb'),
 ('persona_r37c_delivery.read_destination_fence_v1(text)','eb2e71bd89257e4688892a8c9dbf0675'),
 ('persona_r37c_delivery.read_destination_attempt_v1(uuid)','5204df5374b76d74b3adde714797ab9c'),
 ('persona_r37c_delivery.global_request_v1(jsonb)','4b3c6d1ec8d45ed860cb2a6b764a67d2'),
 ('persona_r37c_delivery.global_claim_guard_v1()','39c7b32a9eb1bb18298b05a08ccf57cd'),
 ('persona_r37c_delivery.reserve_global_operation_v1(text,jsonb)','a938b64b8240367e5356614fe4e4eeec'),
 ('persona_r37c_delivery.read_global_reservation_v1(jsonb)','df3f71006fde59d182375e20eb0ec438'),
 ('persona_r37c_delivery.issue_permit_bytes_v1(jsonb,jsonb)','5c2eb7706f0f7c70d526735ed7a27e9b'),
 ('persona_r37c_delivery.issue_claim_guard_v1()','a081d354d3d41f99ad081570af4a1291'),
 ('persona_r37c_delivery.issue_record_guard_v1()','e79fd36ab41947a7edb49c9700a3d7dd'),
 ('persona_r37c_delivery.issue_commit_guard_v1()','e3b50f50d8a9efdea91d5e90de900a89'),
 ('persona_r37c_delivery.claim_permit_issue_v1(jsonb,jsonb)','a23c5aa47264e5215a87593cb2fd7e35'),
 ('persona_r37c_delivery.record_permit_issue_v1(jsonb,jsonb)','177012a4cd5a7332ffb463239332b2d3'),
 ('persona_r37c_delivery.read_permit_issue_v1(uuid)','22bf97c6d644f2a79dbdcefbeb097aca'),
 ('persona_r37c_delivery.dispatch_claim_guard_v1()','ac0c3728092658ae867bcc96c0e5c3d5'),
 ('persona_r37c_delivery.claim_permit_dispatch_v1(jsonb,jsonb)','17069ffc827a565c89941c1b9cc0f5e8'),
 ('persona_r37c_delivery.read_permit_dispatch_v1(uuid)','2409885c95746876ba260a83dc732876')) AS x(sig,body) WHERE NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(x.sig) AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND NOT p.prosecdef AND md5(p.prosrc)=x.body)) OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('persona_r37c_management.observe_self_tls_v2()') AND p.proowner=to_regrole('r37c_tls_observer_v1') AND p.prosecdef AND md5(p.prosrc)='08d193bcee8037992eeb65f29b1c0e63') OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('persona_r37c_control.require_pin_v1(text,text)') AND p.prosecdef AND md5(p.prosrc)='f82463fac95245f560a21445eecdac5b') OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('persona_applied_delivery_admin.c_read_sealed_approval_v1(uuid)') AND p.prosecdef AND md5(p.prosrc)='c6380cb70f267ad84aa1ea569da770d2') OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('integration.private_verify_persona_session_v1(jsonb)') AND p.prosecdef AND md5(p.prosrc)='375ba4ac3b8b9a4c316602b538b81972') OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('persona_admin.b_read_active_execution_v1(text,text,text,text,uuid,text,uuid,uuid)') AND p.proowner=to_regrole('persona_admin_storage_owner_v1') AND NOT p.prosecdef AND md5(p.prosrc)='381624966ba650d9ee7533885c1c8ba5') THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.operation_receipt_v1') AND t.tgname='receipt_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.receipt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.destination_attempt_v1') AND t.tgname='destination_attempt_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.destination_attempt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.global_reservation_v1') AND t.tgname='global_reservation_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.global_claim_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.global_authority_claim_v1') AND t.tgname='global_claim_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.global_claim_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.permit_issue_claim_v1') AND t.tgname='issue_claim_commit_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.issue_commit_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.permit_issue_record_v1') AND t.tgname='issue_record_commit_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.issue_commit_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.permit_dispatch_claim_v1') AND t.tgname='dispatch_claim_commit_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.issue_commit_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_TRIGGER_DRIFT'; END IF;
END $gate$;
CREATE ROLE r37c_c_persona_issuer_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE ROLE r37c_c_persona_dispatch_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
GRANT USAGE ON SCHEMA persona_r37c_management TO persona_r37c_delivery_owner_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_management.observe_self_tls_v2() TO persona_r37c_delivery_owner_v1;
GRANT USAGE ON SCHEMA integration,persona_admin TO persona_r37c_delivery_owner_v1;
GRANT EXECUTE ON FUNCTION integration.private_verify_persona_session_v1(jsonb) TO persona_r37c_delivery_owner_v1;
SET LOCAL ROLE persona_admin_storage_owner_v1;
CREATE FUNCTION persona_admin.c_transport_active_bridge_v1(dep text,pin text,fp text,rc text,bid uuid,cid text,uid uuid,aid uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $b$
BEGIN
 IF rc IS NULL OR rc NOT IN ('applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor') THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_ROLE_DENIED'; END IF;
 RETURN persona_admin.b_read_active_execution_v1(dep,pin,fp,rc,bid,cid,uid,aid);
END $b$;
REVOKE ALL ON FUNCTION persona_admin.c_transport_active_bridge_v1(text,text,text,text,uuid,text,uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_admin.c_transport_active_bridge_v1(text,text,text,text,uuid,text,uuid,uuid) TO persona_r37c_delivery_owner_v1;
RESET ROLE;
SET LOCAL ROLE persona_r37c_delivery_owner_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_guard_v1(allowed text[]) RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN
 IF current_user<>'persona_r37c_delivery_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR NOT coalesce(current_setting('role',true)=ANY(allowed),false) OR persona_r37c_management.observe_self_tls_v2() IS DISTINCT FROM true OR NOT EXISTS(SELECT 1 FROM pg_roles l JOIN pg_auth_members m ON m.member=l.oid JOIN pg_roles e ON e.oid=m.roleid WHERE l.rolname=session_user AND l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND e.rolname=current_setting('role',true) AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND m.set_option AND NOT m.inherit_option AND NOT m.admin_option AND (SELECT count(*) FROM pg_auth_members x WHERE x.member=l.oid)=1 AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid OR x.member=to_regrole('persona_r37c_delivery_owner_v1') OR x.roleid=to_regrole('persona_r37c_delivery_owner_v1'))) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_SESSION_DENIED' USING ERRCODE='42501'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES ('persona_r37c_delivery.exact_keys_v1(jsonb,text[])','4889ade4193d7f8cabeff05f9fc09e11'),
 ('persona_r37c_delivery.pick_v1(jsonb,text[])','a5bba94604a58d4b406c15696cf71b46'),
 ('persona_r37c_delivery.vector_v1(jsonb,text[])','26304f35b9fd3460459421b797e07e05'),
 ('persona_r37c_delivery.row_digest_v1(text,jsonb)','4f23b47c70b117d4e38fb1809626cf8e'),
 ('persona_r37c_delivery.proof_body_v1(jsonb,text)','69b88fe2c795ed026fae5e4381e069c3'),
 ('persona_r37c_delivery.immutable_v1()','bd3dd6948c81bd215eb51ce5fbaa985d'),
 ('persona_r37c_delivery.receipt_guard_v1()','09aec25d5c5fadc063bbd2ae6282e658'),
 ('persona_r37c_delivery.record_stage_v1(jsonb)','0bd4dd03e71d27335edd1c17438e6db1'),
 ('persona_r37c_delivery.read_slot_v1(text,text,uuid,text,uuid,text)','b7a5c03a97e98d651b7d0b1ea1a45311'),
 ('persona_r37c_delivery.read_initial_history_v1(uuid)','dcb6754fc85cd5e7263f25af0f342dfb'),
 ('persona_r37c_delivery.fence_lock_v1()','d01d43c9cafa89d205079b6f4ecbeb35'),
 ('persona_r37c_delivery.fence_proof_body_v1(jsonb,text)','62ce65a1d6bc214a228cc51fec060d33'),
 ('persona_r37c_delivery.advance_destination_fence_v1(jsonb)','94d7a6656d75d427fd14e4565580883a'),
 ('persona_r37c_delivery.prepare_destination_attempt_v1(text,jsonb,jsonb,jsonb)','9f93ed3417de568892d3c362dde17f57'),
 ('persona_r37c_delivery.record_fenced_stage_v1(text,jsonb,jsonb)','5754c8c07ed9d96bfe82c36a7aedfa22'),
 ('persona_r37c_delivery.close_unexecuted_stage_v1(text,jsonb,jsonb,jsonb)','8b0164bdc09b36d5a4f47b1a124fa3ef'),
 ('persona_r37c_delivery.destination_receipt_fence_v1()','4a277fdb714ecb107ff86ed5b4bf68eb'),
 ('persona_r37c_delivery.destination_attempt_guard_v1()','80384da2d3f18d9070844caab3e598eb'),
 ('persona_r37c_delivery.read_destination_fence_v1(text)','eb2e71bd89257e4688892a8c9dbf0675'),
 ('persona_r37c_delivery.read_destination_attempt_v1(uuid)','5204df5374b76d74b3adde714797ab9c'),
 ('persona_r37c_delivery.global_request_v1(jsonb)','4b3c6d1ec8d45ed860cb2a6b764a67d2'),
 ('persona_r37c_delivery.global_claim_guard_v1()','39c7b32a9eb1bb18298b05a08ccf57cd'),
 ('persona_r37c_delivery.reserve_global_operation_v1(text,jsonb)','a938b64b8240367e5356614fe4e4eeec'),
 ('persona_r37c_delivery.read_global_reservation_v1(jsonb)','df3f71006fde59d182375e20eb0ec438'),
 ('persona_r37c_delivery.issue_permit_bytes_v1(jsonb,jsonb)','5c2eb7706f0f7c70d526735ed7a27e9b'),
 ('persona_r37c_delivery.issue_claim_guard_v1()','a081d354d3d41f99ad081570af4a1291'),
 ('persona_r37c_delivery.issue_record_guard_v1()','e79fd36ab41947a7edb49c9700a3d7dd'),
 ('persona_r37c_delivery.issue_commit_guard_v1()','e3b50f50d8a9efdea91d5e90de900a89'),
 ('persona_r37c_delivery.claim_permit_issue_v1(jsonb,jsonb)','a23c5aa47264e5215a87593cb2fd7e35'),
 ('persona_r37c_delivery.record_permit_issue_v1(jsonb,jsonb)','177012a4cd5a7332ffb463239332b2d3'),
 ('persona_r37c_delivery.read_permit_issue_v1(uuid)','22bf97c6d644f2a79dbdcefbeb097aca'),
 ('persona_r37c_delivery.dispatch_claim_guard_v1()','ac0c3728092658ae867bcc96c0e5c3d5'),
 ('persona_r37c_delivery.claim_permit_dispatch_v1(jsonb,jsonb)','17069ffc827a565c89941c1b9cc0f5e8'),
 ('persona_r37c_delivery.read_permit_dispatch_v1(uuid)','2409885c95746876ba260a83dc732876')) AS x(sig,body) WHERE NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(x.sig) AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND NOT p.prosecdef AND md5(p.prosrc)=x.body)) OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('persona_r37c_management.observe_self_tls_v2()') AND p.proowner=to_regrole('r37c_tls_observer_v1') AND p.prosecdef AND md5(p.prosrc)='08d193bcee8037992eeb65f29b1c0e63') OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('persona_r37c_control.require_pin_v1(text,text)') AND p.prosecdef AND md5(p.prosrc)='f82463fac95245f560a21445eecdac5b') OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('persona_applied_delivery_admin.c_read_sealed_approval_v1(uuid)') AND p.prosecdef AND md5(p.prosrc)='c6380cb70f267ad84aa1ea569da770d2') OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('integration.private_verify_persona_session_v1(jsonb)') AND p.prosecdef AND md5(p.prosrc)='375ba4ac3b8b9a4c316602b538b81972') OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('persona_admin.b_read_active_execution_v1(text,text,text,text,uuid,text,uuid,uuid)') AND p.proowner=to_regrole('persona_admin_storage_owner_v1') AND NOT p.prosecdef AND md5(p.prosrc)='381624966ba650d9ee7533885c1c8ba5') THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_DRIFT'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.operation_receipt_v1') AND t.tgname='receipt_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.receipt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.destination_attempt_v1') AND t.tgname='destination_attempt_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.destination_attempt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.global_reservation_v1') AND t.tgname='global_reservation_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.global_claim_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.global_authority_claim_v1') AND t.tgname='global_claim_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.global_claim_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.permit_issue_claim_v1') AND t.tgname='issue_claim_commit_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.issue_commit_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.permit_issue_record_v1') AND t.tgname='issue_record_commit_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.issue_commit_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t WHERE t.tgrelid=to_regclass('persona_r37c_delivery.permit_dispatch_claim_v1') AND t.tgname='dispatch_claim_commit_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.issue_commit_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred) OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid=to_regclass('persona_r37c_delivery.operation_receipt_v1') AND t.tgname='c_transport_receipt_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.c_commit_receipt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND p.prosecdef AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND md5(p.prosrc)='09aec25d5c5fadc063bbd2ae6282e658') OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid=to_regclass('persona_r37c_delivery.destination_attempt_v1') AND t.tgname='c_transport_destination_attempt_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.c_commit_destination_attempt_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND p.prosecdef AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND md5(p.prosrc)='80384da2d3f18d9070844caab3e598eb') OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid=to_regclass('persona_r37c_delivery.global_reservation_v1') AND t.tgname='c_transport_global_reservation_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.c_commit_global_claim_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND p.prosecdef AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND md5(p.prosrc)='39c7b32a9eb1bb18298b05a08ccf57cd') OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid=to_regclass('persona_r37c_delivery.global_authority_claim_v1') AND t.tgname='c_transport_global_claim_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.c_commit_global_claim_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND p.prosecdef AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND md5(p.prosrc)='39c7b32a9eb1bb18298b05a08ccf57cd') OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid=to_regclass('persona_r37c_delivery.permit_issue_claim_v1') AND t.tgname='c_transport_issue_claim_commit_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.c_commit_issue_commit_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND p.prosecdef AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND md5(p.prosrc)='e3b50f50d8a9efdea91d5e90de900a89') OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid=to_regclass('persona_r37c_delivery.permit_issue_record_v1') AND t.tgname='c_transport_issue_record_commit_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.c_commit_issue_commit_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND p.prosecdef AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND md5(p.prosrc)='e3b50f50d8a9efdea91d5e90de900a89') OR NOT EXISTS(SELECT 1 FROM pg_trigger t JOIN pg_proc p ON p.oid=t.tgfoid WHERE t.tgrelid=to_regclass('persona_r37c_delivery.permit_dispatch_claim_v1') AND t.tgname='c_transport_dispatch_claim_commit_guard' AND t.tgfoid=to_regprocedure('persona_r37c_delivery.c_commit_issue_commit_guard_v1()') AND t.tgenabled='O' AND t.tgdeferrable AND t.tginitdeferred AND p.prosecdef AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND md5(p.prosrc)='e3b50f50d8a9efdea91d5e90de900a89') THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_TRIGGER_DRIFT'; END IF;
END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_guard_v1(text[]) FROM PUBLIC;
CREATE FUNCTION persona_r37c_delivery.c_transport_lock_v1() RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); PERFORM persona_r37c_delivery.fence_lock_v1(); RETURN true; END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_lock_v1() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_lock_v1() TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_fence_v1(dep text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); RETURN persona_r37c_delivery.read_destination_fence_v1(dep); END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_fence_v1(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_fence_v1(text) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_attempt_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); RETURN persona_r37c_delivery.read_destination_attempt_v1(id); END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_attempt_v1(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_attempt_v1(uuid) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_slot_v1(k text,dep text,id uuid,w text,e uuid,wire text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); RETURN persona_r37c_delivery.read_slot_v1(k,dep,id,w,e,wire); END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_slot_v1(text,text,uuid,text,uuid,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_slot_v1(text,text,uuid,text,uuid,text) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_session_v1(claims jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$DECLARE u uuid; BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); IF claims->>'aal' IS DISTINCT FROM 'aal2' THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_MFA_DENIED'; END IF; u:=integration.private_verify_persona_session_v1(claims); IF u IS NULL OR u IS DISTINCT FROM (claims->>'sub')::uuid THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_SESSION_DENIED'; END IF; RETURN u; END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_session_v1(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_session_v1(jsonb) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_active_v1(dep text,pin text,fp text,rc text,bid uuid,cid text,uid uuid,aid uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); RETURN persona_admin.c_transport_active_bridge_v1(dep,pin,fp,rc,bid,cid,uid,aid); END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_active_v1(text,text,text,text,uuid,text,uuid,uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_active_v1(text,text,text,text,uuid,text,uuid,uuid) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_reservation_v1(q jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); RETURN persona_r37c_delivery.read_global_reservation_v1(q); END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_reservation_v1(jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_reservation_v1(jsonb) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_issue_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); RETURN persona_r37c_delivery.read_permit_issue_v1(id); END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_issue_v1(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_issue_v1(uuid) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_dispatch_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); RETURN persona_r37c_delivery.read_permit_dispatch_v1(id); END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_dispatch_v1(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_dispatch_v1(uuid) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_approval_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); RETURN persona_applied_delivery_admin.c_read_sealed_approval_v1(id); END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_approval_v1(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_approval_v1(uuid) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_history_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); RETURN persona_r37c_delivery.read_initial_history_v1(id); END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_history_v1(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_history_v1(uuid) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_pin_v1(dep text,pin text) RETURNS boolean LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1','r37c_c_persona_dispatch_v1']::text[]); RETURN persona_r37c_control.require_pin_v1(dep,pin); END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_pin_v1(text,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_pin_v1(text,text) TO r37c_c_persona_issuer_v1,r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_reserve_v1(raw text,q jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$DECLARE result jsonb; BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1']::text[]); result:=persona_r37c_delivery.reserve_global_operation_v1(raw,q);
 SET CONSTRAINTS persona_r37c_delivery.global_reservation_guard, persona_r37c_delivery.global_claim_guard IMMEDIATE;
 SET CONSTRAINTS persona_r37c_delivery.global_reservation_guard, persona_r37c_delivery.global_claim_guard DEFERRED;
 RETURN result; END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_reserve_v1(text,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_reserve_v1(text,jsonb) TO r37c_c_persona_issuer_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_claim_issue_v1(q jsonb,b jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$DECLARE result jsonb; BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1']::text[]); result:=persona_r37c_delivery.claim_permit_issue_v1(q,b);
 SET CONSTRAINTS persona_r37c_delivery.issue_claim_commit_guard IMMEDIATE;
 SET CONSTRAINTS persona_r37c_delivery.issue_claim_commit_guard DEFERRED;
 RETURN result; END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_claim_issue_v1(jsonb,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_claim_issue_v1(jsonb,jsonb) TO r37c_c_persona_issuer_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_record_issue_v1(q jsonb,p jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$DECLARE result jsonb; BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_issuer_v1']::text[]); result:=persona_r37c_delivery.record_permit_issue_v1(q,p);
 SET CONSTRAINTS persona_r37c_delivery.issue_record_commit_guard IMMEDIATE;
 SET CONSTRAINTS persona_r37c_delivery.issue_record_commit_guard DEFERRED;
 RETURN result; END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_record_issue_v1(jsonb,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_record_issue_v1(jsonb,jsonb) TO r37c_c_persona_issuer_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_claim_dispatch_v1(q jsonb,p jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$DECLARE result jsonb; BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_dispatch_v1']::text[]); result:=persona_r37c_delivery.claim_permit_dispatch_v1(q,p);
 SET CONSTRAINTS persona_r37c_delivery.dispatch_claim_commit_guard IMMEDIATE;
 SET CONSTRAINTS persona_r37c_delivery.dispatch_claim_commit_guard DEFERRED;
 RETURN result; END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_claim_dispatch_v1(jsonb,jsonb) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_claim_dispatch_v1(jsonb,jsonb) TO r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_transport_write_v1(raw text,q jsonb,p jsonb,dispatch_sha text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$DECLARE result jsonb; id uuid; issued jsonb; admitted jsonb; BEGIN PERFORM persona_r37c_delivery.c_transport_guard_v1(ARRAY['r37c_c_persona_dispatch_v1']::text[]);
 PERFORM persona_r37c_delivery.fence_lock_v1();
 id:=(q->'selector'->>'operation_id')::uuid;
 IF id IS NULL OR dispatch_sha IS NULL OR dispatch_sha !~ '^[0-9a-f]{64}$' OR p->>'signed_sha256' IS DISTINCT FROM dispatch_sha THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_DISPATCH_DENIED'; END IF;
 issued:=persona_r37c_delivery.read_permit_issue_v1(id); admitted:=persona_r37c_delivery.read_permit_dispatch_v1(id); IF issued->>'state' IS DISTINCT FROM 'issued' OR issued->'proof' IS DISTINCT FROM p OR admitted IS DISTINCT FROM jsonb_build_object('state','claimed','signed_sha256',dispatch_sha) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_DISPATCH_DENIED'; END IF;
 result:=persona_r37c_delivery.record_fenced_stage_v1(raw,q,p);
 SET CONSTRAINTS persona_r37c_delivery.receipt_guard, persona_r37c_delivery.destination_attempt_guard IMMEDIATE;
 SET CONSTRAINTS persona_r37c_delivery.receipt_guard, persona_r37c_delivery.destination_attempt_guard DEFERRED;
 RETURN result; END$new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_transport_write_v1(text,jsonb,jsonb,text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_transport_write_v1(text,jsonb,jsonb,text) TO r37c_c_persona_dispatch_v1;
CREATE FUNCTION persona_r37c_delivery.c_commit_receipt_guard_v1() RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$
DECLARE c jsonb:=NEW.command; b jsonb:=c->'proof'->'operation'->'body'; n bigint:=floor(extract(epoch FROM clock_timestamp()))::bigint; BEGIN
 IF current_user<>'persona_r37c_delivery_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR (b->>'expires_at') IS NULL OR n>=(b->>'expires_at')::bigint OR NEW.writer_xid IS DISTINCT FROM pg_current_xact_id() OR NEW.operation_id IS DISTINCT FROM (b->>'operation_id')::uuid OR NEW.intent_id IS DISTINCT FROM (b->>'intent_id')::uuid OR NEW.stage IS DISTINCT FROM b->>'stage' OR NEW.operation_sha256 IS DISTINCT FROM c->'proof'->'operation'->>'signed_sha256' OR NEW.manifest_sha256 IS DISTINCT FROM c->>'manifest_sha256' THEN RAISE EXCEPTION 'R37C_C_RECEIPT_DENIED'; END IF;
 PERFORM persona_r37c_control.require_pin_v1(b->>'deployment',NEW.manifest_sha256);
 IF EXISTS(SELECT 1 FROM persona_r37c_delivery.operation_receipt_v1 x WHERE x.operation_id<>NEW.operation_id AND (x.operation_id=NEW.grant_id OR x.grant_id=NEW.operation_id)) THEN RAISE EXCEPTION 'R37C_C_AUTHORITY_REUSE'; END IF;
 CASE NEW.stage WHEN 'consume_intent' THEN IF NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.consumption_intent_v1 x WHERE x.operation_id=NEW.operation_id AND x.intent_id=NEW.intent_id) THEN RAISE EXCEPTION 'R37C_C_ORPHAN_RECEIPT'; END IF;
WHEN 'attest_intent' THEN IF NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.intent_attestation_v1 x WHERE x.operation_id=NEW.operation_id AND x.intent_id=NEW.intent_id) THEN RAISE EXCEPTION 'R37C_C_ORPHAN_RECEIPT'; END IF;
WHEN 'write_completion' THEN IF NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.completion_v1 x WHERE x.operation_id=NEW.operation_id AND x.intent_id=NEW.intent_id) THEN RAISE EXCEPTION 'R37C_C_ORPHAN_RECEIPT'; END IF;
WHEN 'attest_completion' THEN IF NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.completion_attestation_v1 x WHERE x.operation_id=NEW.operation_id AND x.intent_id=NEW.intent_id) THEN RAISE EXCEPTION 'R37C_C_ORPHAN_RECEIPT'; END IF; ELSE RAISE EXCEPTION 'R37C_C_STAGE_DENIED'; END CASE;
 RETURN NULL;
END $new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_commit_receipt_guard_v1() FROM PUBLIC;
CREATE FUNCTION persona_r37c_delivery.c_commit_destination_attempt_guard_v1() RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$
DECLARE r persona_r37c_delivery.operation_receipt_v1%ROWTYPE; BEGIN
 PERFORM persona_r37c_delivery.fence_lock_v1(); SELECT * INTO r FROM persona_r37c_delivery.operation_receipt_v1 x WHERE x.operation_id=NEW.operation_id;
 IF NEW.writer_xid<>pg_current_xact_id() OR (NEW.state='executed' AND (r.operation_id IS NULL OR r.writer_xid<>NEW.writer_xid OR r.intent_id IS DISTINCT FROM NEW.intent_id OR r.stage IS DISTINCT FROM NEW.stage OR NEW.command_jsonb_sha256 IS DISTINCT FROM encode(sha256(convert_to(r.command::text,'UTF8')),'hex'))) OR (NEW.state='nonexecution' AND r.operation_id IS NOT NULL) THEN RAISE EXCEPTION 'R37C_C_ATTEMPT_ORPHAN'; END IF;
 IF NEW.state='executed' THEN
  IF floor(extract(epoch FROM clock_timestamp()))::bigint>=(NEW.permit->'body'->>'expires_at')::bigint OR NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.destination_fence_event_v1 x WHERE x.deployment=NEW.deployment AND x.enabled AND x.fence_sha256=NEW.permit->'body'->>'fence_sha256' AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.destination_fence_event_v1 y WHERE y.deployment=x.deployment AND y.revision>x.revision)) THEN RAISE EXCEPTION 'R37C_C_ATTEMPT_EXPIRED_OR_STOPPED'; END IF;
 ELSE
  IF floor(extract(epoch FROM clock_timestamp()))::bigint>=(NEW.closure->'body'->>'expires_at')::bigint OR EXISTS(SELECT 1 FROM persona_r37c_delivery.operation_receipt_v1 x WHERE x.intent_id=NEW.intent_id AND x.stage=NEW.stage) THEN RAISE EXCEPTION 'R37C_C_CLOSURE_EXPIRED_OR_EXECUTED'; END IF;
 END IF;
 RETURN NULL;
END $new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_commit_destination_attempt_guard_v1() FROM PUBLIC;
CREATE FUNCTION persona_r37c_delivery.c_commit_global_claim_guard_v1() RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$
DECLARE r persona_r37c_delivery.global_reservation_v1%ROWTYPE; s jsonb; n bigint; BEGIN
 IF current_user<>'persona_r37c_delivery_owner_v1' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R37C_C_GLOBAL_OWNER_ONLY'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 SELECT * INTO STRICT r FROM persona_r37c_delivery.global_reservation_v1 x WHERE x.operation_id=NEW.operation_id;
 s:=persona_r37c_delivery.global_request_v1(r.request); n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF r.writer_xid IS DISTINCT FROM pg_current_xact_id() OR n<r.reserved_at OR n>=(r.request->>'expires_at')::bigint THEN RAISE EXCEPTION 'R37C_C_GLOBAL_TX_DENIED'; END IF;
 PERFORM persona_r37c_control.require_pin_v1(s->>'deployment',r.request->>'manifest_sha256');
 IF EXISTS(SELECT 1 FROM persona_r37c_delivery.operation_receipt_v1 x WHERE x.operation_id IN((s->>'operation_id')::uuid,(s->>'grant_id')::uuid) OR x.grant_id IN((s->>'operation_id')::uuid,(s->>'grant_id')::uuid) OR x.operation_sha256 IN(s->>'operation_sha256',s->>'grant_sha256') OR x.grant_sha256 IN(s->>'operation_sha256',s->>'grant_sha256')) THEN RAISE EXCEPTION 'R37C_C_GLOBAL_HISTORICAL_CONFLICT'; END IF;
 IF (SELECT count(*) FROM persona_r37c_delivery.global_authority_claim_v1 x WHERE x.operation_id=r.operation_id)<>(CASE WHEN s->>'grant_id' IS NULL THEN 1 ELSE 2 END) OR NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.global_authority_claim_v1 x WHERE x.operation_id=r.operation_id AND x.claim_kind='operation' AND x.claim_id=r.operation_id AND x.claim_sha256=s->>'operation_sha256') OR (s->>'grant_id' IS NOT NULL AND NOT EXISTS(SELECT 1 FROM persona_r37c_delivery.global_authority_claim_v1 x WHERE x.operation_id=r.operation_id AND x.claim_kind='grant' AND x.claim_id=(s->>'grant_id')::uuid AND x.claim_sha256=s->>'grant_sha256')) THEN RAISE EXCEPTION 'R37C_C_GLOBAL_CLAIM_INCOMPLETE'; END IF;
 RETURN NEW;
END $new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_commit_global_claim_guard_v1() FROM PUBLIC;
CREATE FUNCTION persona_r37c_delivery.c_commit_issue_commit_guard_v1() RETURNS trigger LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $new$
DECLARE q jsonb; b jsonb; BEGIN
 PERFORM persona_r37c_delivery.fence_lock_v1(); SELECT request INTO STRICT q FROM persona_r37c_delivery.global_reservation_v1 r WHERE r.operation_id=NEW.operation_id;
 SELECT body INTO STRICT b FROM persona_r37c_delivery.permit_issue_claim_v1 c WHERE c.operation_id=NEW.operation_id;
 PERFORM persona_r37c_delivery.issue_permit_bytes_v1(q,b); RETURN NULL;
END $new$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_commit_issue_commit_guard_v1() FROM PUBLIC;
CREATE CONSTRAINT TRIGGER c_transport_receipt_guard AFTER INSERT ON persona_r37c_delivery.operation_receipt_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.c_commit_receipt_guard_v1();
CREATE CONSTRAINT TRIGGER c_transport_destination_attempt_guard AFTER INSERT ON persona_r37c_delivery.destination_attempt_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.c_commit_destination_attempt_guard_v1();
CREATE CONSTRAINT TRIGGER c_transport_global_reservation_guard AFTER INSERT ON persona_r37c_delivery.global_reservation_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.c_commit_global_claim_guard_v1();
CREATE CONSTRAINT TRIGGER c_transport_global_claim_guard AFTER INSERT ON persona_r37c_delivery.global_authority_claim_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.c_commit_global_claim_guard_v1();
CREATE CONSTRAINT TRIGGER c_transport_issue_claim_commit_guard AFTER INSERT ON persona_r37c_delivery.permit_issue_claim_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.c_commit_issue_commit_guard_v1();
CREATE CONSTRAINT TRIGGER c_transport_issue_record_commit_guard AFTER INSERT ON persona_r37c_delivery.permit_issue_record_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.c_commit_issue_commit_guard_v1();
CREATE CONSTRAINT TRIGGER c_transport_dispatch_claim_commit_guard AFTER INSERT ON persona_r37c_delivery.permit_dispatch_claim_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.c_commit_issue_commit_guard_v1();
GRANT USAGE ON SCHEMA persona_r37c_delivery TO r37c_c_persona_issuer_v1;
GRANT USAGE ON SCHEMA persona_r37c_delivery TO r37c_c_persona_dispatch_v1;
RESET ROLE;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE member='r37c_c_persona_issuer_v1'::regrole OR roleid='r37c_c_persona_issuer_v1'::regrole) OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='persona_r37c_delivery'::regnamespace AND c.relkind='r' AND (has_table_privilege('r37c_c_persona_issuer_v1',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege('r37c_c_persona_issuer_v1',c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='persona_r37c_delivery'::regnamespace AND has_function_privilege('r37c_c_persona_issuer_v1',p.oid,'EXECUTE') IS DISTINCT FROM (p.oid IN('persona_r37c_delivery.c_transport_lock_v1()'::regprocedure,'persona_r37c_delivery.c_transport_fence_v1(text)'::regprocedure,'persona_r37c_delivery.c_transport_attempt_v1(uuid)'::regprocedure,'persona_r37c_delivery.c_transport_slot_v1(text,text,uuid,text,uuid,text)'::regprocedure,'persona_r37c_delivery.c_transport_session_v1(jsonb)'::regprocedure,'persona_r37c_delivery.c_transport_active_v1(text,text,text,text,uuid,text,uuid,uuid)'::regprocedure,'persona_r37c_delivery.c_transport_reservation_v1(jsonb)'::regprocedure,'persona_r37c_delivery.c_transport_issue_v1(uuid)'::regprocedure,'persona_r37c_delivery.c_transport_dispatch_v1(uuid)'::regprocedure,'persona_r37c_delivery.c_transport_approval_v1(uuid)'::regprocedure,'persona_r37c_delivery.c_transport_history_v1(uuid)'::regprocedure,'persona_r37c_delivery.c_transport_pin_v1(text,text)'::regprocedure,'persona_r37c_delivery.c_transport_reserve_v1(text,jsonb)'::regprocedure,'persona_r37c_delivery.c_transport_claim_issue_v1(jsonb,jsonb)'::regprocedure,'persona_r37c_delivery.c_transport_record_issue_v1(jsonb,jsonb)'::regprocedure))) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_ACL_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE member='r37c_c_persona_dispatch_v1'::regrole OR roleid='r37c_c_persona_dispatch_v1'::regrole) OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='persona_r37c_delivery'::regnamespace AND c.relkind='r' AND (has_table_privilege('r37c_c_persona_dispatch_v1',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege('r37c_c_persona_dispatch_v1',c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='persona_r37c_delivery'::regnamespace AND has_function_privilege('r37c_c_persona_dispatch_v1',p.oid,'EXECUTE') IS DISTINCT FROM (p.oid IN('persona_r37c_delivery.c_transport_lock_v1()'::regprocedure,'persona_r37c_delivery.c_transport_fence_v1(text)'::regprocedure,'persona_r37c_delivery.c_transport_attempt_v1(uuid)'::regprocedure,'persona_r37c_delivery.c_transport_slot_v1(text,text,uuid,text,uuid,text)'::regprocedure,'persona_r37c_delivery.c_transport_session_v1(jsonb)'::regprocedure,'persona_r37c_delivery.c_transport_active_v1(text,text,text,text,uuid,text,uuid,uuid)'::regprocedure,'persona_r37c_delivery.c_transport_reservation_v1(jsonb)'::regprocedure,'persona_r37c_delivery.c_transport_issue_v1(uuid)'::regprocedure,'persona_r37c_delivery.c_transport_dispatch_v1(uuid)'::regprocedure,'persona_r37c_delivery.c_transport_approval_v1(uuid)'::regprocedure,'persona_r37c_delivery.c_transport_history_v1(uuid)'::regprocedure,'persona_r37c_delivery.c_transport_pin_v1(text,text)'::regprocedure,'persona_r37c_delivery.c_transport_claim_dispatch_v1(jsonb,jsonb)'::regprocedure,'persona_r37c_delivery.c_transport_write_v1(text,jsonb,jsonb,text)'::regprocedure))) THEN RAISE EXCEPTION 'R37C_C_TRANSPORT_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
