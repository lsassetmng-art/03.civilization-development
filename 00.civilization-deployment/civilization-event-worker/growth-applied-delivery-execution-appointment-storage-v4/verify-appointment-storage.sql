-- Run ONLY after an approved installation in the disposable PG17 fixture.
-- Checks catalog, rejects a V4 event without evidence, and rolls back the test TX.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='20s';
DO $test$
DECLARE x persona_admin.appointment_event%ROWTYPE; before_count bigint; denied boolean:=false;
BEGIN
 IF current_user<>'persona_admin_storage_owner_v1' OR current_setting('persona_admin.execution_appointment_storage_test_approved',true) IS DISTINCT FROM 'yes' THEN RAISE EXCEPTION 'R37C_TEST_DENIED'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_class WHERE oid='persona_admin.execution_appointment_evidence_v4'::regclass AND relowner=current_user::regrole AND relrowsecurity AND relforcerowsecurity) OR (SELECT count(*) FROM pg_trigger WHERE tgrelid='persona_admin.execution_appointment_evidence_v4'::regclass AND tgname IN ('immutable_row','immutable_truncate') AND tgenabled='O' AND tgfoid='persona_admin.reject_appointment_mutation_v1()'::regprocedure)<>2 THEN RAISE EXCEPTION 'R37C_TEST_STORAGE_GUARD'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='persona_admin.appointment_event'::regclass AND tgname='execution_appointment_v4_guard' AND tgenabled='O' AND tgfoid='persona_admin.guard_execution_appointment_event_v4()'::regprocedure) OR NOT EXISTS(SELECT 1 FROM pg_constraint WHERE conrelid='persona_admin.appointment_event'::regclass AND conname='appointment_event_role_code_v4_check' AND convalidated) THEN RAISE EXCEPTION 'R37C_TEST_LINEAGE_GUARD'; END IF;
 IF EXISTS(SELECT 1 FROM persona_admin.execution_appointment_evidence_v4) THEN RAISE EXCEPTION 'R37C_TEST_EXPECT_EMPTY_NEW_STORAGE'; END IF;
 SELECT count(*) INTO before_count FROM persona_admin.appointment_event;
 SELECT * INTO STRICT x FROM persona_admin.appointment_event ORDER BY event_id LIMIT 1;
 x.event_id:=gen_random_uuid(); x.approval_ref:=gen_random_uuid(); x.role_code:='applied_delivery_consumer';
 BEGIN
  INSERT INTO persona_admin.appointment_event SELECT (x).*;
 EXCEPTION WHEN insufficient_privilege THEN
  IF SQLERRM IS DISTINCT FROM 'R37C_V4_EVIDENCE_REQUIRED' THEN RAISE; END IF;
  denied:=true;
 END;
 IF NOT denied OR (SELECT count(*) FROM persona_admin.appointment_event)<>before_count THEN RAISE EXCEPTION 'R37C_TEST_UNGUARDED_V4_EVENT'; END IF;
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid='persona_admin.execution_appointment_evidence_v4'::regclass AND a.grantee<>c.relowner) THEN RAISE EXCEPTION 'R37C_TEST_ACL'; END IF;
 RAISE NOTICE 'R37C_V4_CATALOG_AND_UNGUARDED_INSERT_DENIED=PASS';
END $test$;
ROLLBACK;
