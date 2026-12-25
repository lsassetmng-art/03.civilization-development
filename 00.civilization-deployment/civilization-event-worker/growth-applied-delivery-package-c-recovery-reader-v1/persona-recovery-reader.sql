-- R37C C recovery reader: append-only migration of narrow READ authority only.
-- No LOGIN or membership provision; no write grant, no table SELECT grant.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='20s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR session_user<>current_user OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('persona.r37c_c_recovery_reader_install_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 IF NOT (EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_delivery.record_stage_v1(jsonb)') AND proowner=to_regrole('persona_r37c_delivery_owner_v1') AND prosecdef=false AND md5(prosrc)='0bd4dd03e71d27335edd1c17438e6db1')
 AND EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_delivery.receipt_guard_v1()') AND proowner=to_regrole('persona_r37c_delivery_owner_v1') AND prosecdef=false AND md5(prosrc)='09aec25d5c5fadc063bbd2ae6282e658')
 AND EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_management.observe_self_tls_v2()') AND proowner=to_regrole('r37c_tls_observer_v1') AND prosecdef=true AND md5(prosrc)='08d193bcee8037992eeb65f29b1c0e63')) OR to_regrole('r37c_c_persona_recovery_reader_v1') IS NOT NULL OR to_regprocedure('persona_r37c_delivery.c_recovery_receipt_v1(jsonb)') IS NOT NULL OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid=to_regclass('persona_r37c_delivery.operation_receipt_v1') AND relowner=to_regrole('persona_r37c_delivery_owner_v1') AND relrowsecurity AND relforcerowsecurity) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('persona_r37c_delivery_owner_v1') OR roleid=to_regrole('persona_r37c_delivery_owner_v1')) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_BASELINE_DENIED'; END IF;
END $gate$;
CREATE ROLE r37c_c_persona_recovery_reader_v1 NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
GRANT USAGE ON SCHEMA persona_r37c_management TO persona_r37c_delivery_owner_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_management.observe_self_tls_v2() TO persona_r37c_delivery_owner_v1;
SET LOCAL ROLE persona_r37c_delivery_owner_v1;
CREATE FUNCTION persona_r37c_delivery.c_recovery_receipt_v1(s jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE op uuid; gid uuid; iid uuid; eid uuid; oh text; gh text; st text; v record; result_state text:='unknown'; epoch bigint:=NULL; target jsonb;
BEGIN
 IF current_user<>'persona_r37c_delivery_owner_v1' OR current_setting('role',true) IS DISTINCT FROM 'r37c_c_persona_recovery_reader_v1' OR current_setting('transaction_isolation')<>'read committed' OR persona_r37c_management.observe_self_tls_v2() IS DISTINCT FROM true OR NOT EXISTS(SELECT 1 FROM pg_roles l JOIN pg_auth_members m ON m.member=l.oid JOIN pg_roles e ON e.oid=m.roleid WHERE l.rolname=session_user AND l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND e.rolname='r37c_c_persona_recovery_reader_v1' AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND m.set_option AND NOT m.inherit_option AND NOT m.admin_option AND (SELECT count(*) FROM pg_auth_members WHERE member=l.oid)=1 AND NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE member=e.oid)) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_SESSION_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT (EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_delivery.record_stage_v1(jsonb)') AND proowner=to_regrole('persona_r37c_delivery_owner_v1') AND prosecdef=false AND md5(prosrc)='0bd4dd03e71d27335edd1c17438e6db1')
 AND EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_delivery.receipt_guard_v1()') AND proowner=to_regrole('persona_r37c_delivery_owner_v1') AND prosecdef=false AND md5(prosrc)='09aec25d5c5fadc063bbd2ae6282e658')
 AND EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_management.observe_self_tls_v2()') AND proowner=to_regrole('r37c_tls_observer_v1') AND prosecdef=true AND md5(prosrc)='08d193bcee8037992eeb65f29b1c0e63')) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_DRIFT'; END IF;
 IF persona_r37c_delivery.exact_keys_v1(s,ARRAY['deployment','intent_id','world','event_id','wire_sha256','stage','operation_id','operation_sha256','grant_id','grant_sha256']::text[]) IS DISTINCT FROM true OR octet_length(s::text)>4096 OR EXISTS(SELECT 1 FROM jsonb_each(s) j WHERE jsonb_typeof(j.value)<>'string' AND NOT(j.key IN('grant_id','grant_sha256') AND j.value='null'::jsonb)) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_SELECTOR_DENIED'; END IF;
 op:=(s->>'operation_id')::uuid; gid:=(s->>'grant_id')::uuid; iid:=(s->>'intent_id')::uuid; eid:=(s->>'event_id')::uuid; oh:=s->>'operation_sha256'; gh:=s->>'grant_sha256'; st:=s->>'stage';
 IF s->>'deployment' !~ '^[A-Za-z0-9._:-]{1,128}$' OR s->>'world' NOT IN('business','game','governance','streaming','system') OR s->>'wire_sha256' !~ '^[0-9a-f]{64}$' OR oh !~ '^[0-9a-f]{64}$' OR st NOT IN('consume_intent','attest_intent','write_source_receipt','attest_source_receipt','write_completion','attest_completion') OR op::text IS DISTINCT FROM s->>'operation_id' OR iid::text IS DISTINCT FROM s->>'intent_id' OR eid::text IS DISTINCT FROM s->>'event_id' OR op=iid OR op=eid OR iid=eid OR '00000000-0000-0000-0000-000000000000'::uuid IN(op,iid,eid) OR (gid IS NULL)<>(gh IS NULL) OR (gid IS NOT NULL AND (gid::text IS DISTINCT FROM s->>'grant_id' OR gid IN(op,iid,eid,'00000000-0000-0000-0000-000000000000'::uuid) OR gh !~ '^[0-9a-f]{64}$' OR gh=oh OR st='consume_intent')) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_SELECTOR_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 -- A single SQL snapshot counts matches and obtains the row in one statement. A negative result is not a rollback proof.
 SELECT count(*) OVER () AS matches,x.operation_id,x.operation_sha256,x.grant_id,x.grant_sha256,x.intent_id,x.stage,x.command->'proof'->'target' AS target,x.writer_xid,x.recorded_at INTO v FROM persona_r37c_delivery.operation_receipt_v1 x WHERE x.operation_id IN(op,gid) OR x.grant_id IN(op,gid) OR x.operation_sha256 IN(oh,gh) OR x.grant_sha256 IN(oh,gh) OR (x.intent_id=iid AND x.stage=st) ORDER BY x.operation_id LIMIT 1;
 IF NOT FOUND THEN result_state:='absent';
 ELSIF v.matches<>1 THEN result_state:='conflict';
 ELSE
  target:=v.target;
  IF st NOT IN('consume_intent','attest_intent','write_completion','attest_completion') OR v.operation_id IS DISTINCT FROM op OR v.operation_sha256 IS DISTINCT FROM oh OR v.grant_id IS DISTINCT FROM gid OR v.grant_sha256 IS DISTINCT FROM gh OR v.intent_id IS DISTINCT FROM iid OR v.stage IS DISTINCT FROM st OR persona_r37c_delivery.pick_v1(target,ARRAY['deployment','intent_id','world','event_id','wire_sha256']::text[]) IS DISTINCT FROM persona_r37c_delivery.pick_v1(s,ARRAY['deployment','intent_id','world','event_id','wire_sha256']::text[]) THEN result_state:='conflict';
  ELSIF v.writer_xid=pg_current_xact_id() THEN result_state:='unknown';
  ELSE result_state:='committed'; epoch:=v.recorded_at; END IF;
 END IF;
 RETURN jsonb_build_object('selector',s,'owner','persona','state',result_state,'recorded_at',epoch);
END $f$;
REVOKE ALL ON FUNCTION persona_r37c_delivery.c_recovery_receipt_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA persona_r37c_delivery TO r37c_c_persona_recovery_reader_v1;
GRANT EXECUTE ON FUNCTION persona_r37c_delivery.c_recovery_receipt_v1(jsonb) TO r37c_c_persona_recovery_reader_v1;
RESET ROLE;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE member='r37c_c_persona_recovery_reader_v1'::regrole OR roleid='r37c_c_persona_recovery_reader_v1'::regrole) OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='persona_r37c_delivery'::regnamespace AND c.relkind='r' AND (has_table_privilege('r37c_c_persona_recovery_reader_v1',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege('r37c_c_persona_recovery_reader_v1',c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='persona_r37c_delivery'::regnamespace AND p.proname<>'c_recovery_receipt_v1' AND has_function_privilege('r37c_c_persona_recovery_reader_v1',p.oid,'EXECUTE')) OR NOT has_function_privilege('r37c_c_persona_recovery_reader_v1','persona_r37c_delivery.c_recovery_receipt_v1(jsonb)','EXECUTE') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='persona_r37c_delivery.c_recovery_receipt_v1(jsonb)'::regprocedure AND (a.grantee NOT IN(p.proowner,'r37c_c_persona_recovery_reader_v1'::regrole) OR (a.grantee<>p.proowner AND a.is_grantable))) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
