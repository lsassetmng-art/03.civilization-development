-- Owner-only global ID namespace. No runtime writer, remote permit, or production activation.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='30s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR session_user<>current_user OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('server_encoding')<>'UTF8' OR current_setting('transaction_isolation')<>'read committed' OR current_setting('persona.r37c_c_global_reservation_install_approved',true) IS DISTINCT FROM 'yes' THEN RAISE EXCEPTION 'R37C_C_GLOBAL_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='persona_r37c_delivery_owner_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('persona_r37c_delivery_owner_v1') OR roleid=to_regrole('persona_r37c_delivery_owner_v1')) OR NOT EXISTS(SELECT 1 FROM pg_namespace WHERE nspname='persona_r37c_delivery' AND nspowner=to_regrole('persona_r37c_delivery_owner_v1')) THEN RAISE EXCEPTION 'R37C_C_GLOBAL_OWNER_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES ('persona_r37c_delivery.proof_body_v1(jsonb,text)','69b88fe2c795ed026fae5e4381e069c3'),('persona_r37c_delivery.record_stage_v1(jsonb)','0bd4dd03e71d27335edd1c17438e6db1'),('persona_r37c_delivery.receipt_guard_v1()','09aec25d5c5fadc063bbd2ae6282e658'),('persona_r37c_delivery.exact_keys_v1(jsonb,text[])','4889ade4193d7f8cabeff05f9fc09e11'),('persona_r37c_delivery.pick_v1(jsonb,text[])','a5bba94604a58d4b406c15696cf71b46'),('persona_r37c_delivery.immutable_v1()','bd3dd6948c81bd215eb51ce5fbaa985d')) AS x(sig,body) WHERE NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(x.sig) AND md5(p.prosrc)=x.body AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND NOT p.prosecdef)) OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('persona_r37c_control.require_pin_v1(text,text)') AND p.prosecdef AND md5(p.prosrc)='f82463fac95245f560a21445eecdac5b') THEN RAISE EXCEPTION 'R37C_C_GLOBAL_SOURCE_DENIED'; END IF;
 -- No implicit historical import. Peer emptiness and writer quiescence need independent rollout proof.
 IF EXISTS(SELECT 1 FROM persona_r37c_delivery.operation_receipt_v1) THEN RAISE EXCEPTION 'R37C_C_GLOBAL_HISTORICAL_IMPORT_REQUIRED'; END IF;
END $gate$;
SET LOCAL ROLE persona_r37c_delivery_owner_v1;
CREATE FUNCTION persona_r37c_delivery.global_request_v1(q jsonb) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE s jsonb; k text; v text; op uuid; gid uuid; iid uuid; eid uuid; BEGIN
 IF persona_r37c_delivery.exact_keys_v1(q,ARRAY['selector','manifest_sha256','command_sha256','expires_at']) IS DISTINCT FROM true OR jsonb_typeof(q->'expires_at') IS DISTINCT FROM 'number' OR coalesce(q->>'expires_at','') !~ '^[1-9][0-9]{0,15}$' OR (q->>'expires_at')::bigint>9007199254740991 THEN RAISE EXCEPTION 'R37C_C_GLOBAL_REQUEST_DENIED'; END IF;
 s:=q->'selector';
 IF persona_r37c_delivery.exact_keys_v1(s,ARRAY['deployment','intent_id','world','event_id','wire_sha256','stage','operation_id','operation_sha256','grant_id','grant_sha256']) IS DISTINCT FROM true OR coalesce(s->>'deployment','') !~ '^[A-Za-z0-9._:-]{1,128}$' OR NOT coalesce(s->>'world' IN ('business','game','governance','streaming','system'),false) OR NOT coalesce(s->>'stage' IN ('consume_intent','attest_intent','write_source_receipt','attest_source_receipt','write_completion','attest_completion'),false) THEN RAISE EXCEPTION 'R37C_C_GLOBAL_REQUEST_DENIED'; END IF;
 FOREACH k IN ARRAY ARRAY['deployment','world','stage','intent_id','event_id','operation_id','wire_sha256','operation_sha256'] LOOP IF jsonb_typeof(s->k) IS DISTINCT FROM 'string' THEN RAISE EXCEPTION 'R37C_C_GLOBAL_REQUEST_DENIED'; END IF; END LOOP;
 FOREACH k IN ARRAY ARRAY['manifest_sha256','command_sha256'] LOOP IF jsonb_typeof(q->k) IS DISTINCT FROM 'string' OR coalesce(q->>k,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37C_C_GLOBAL_REQUEST_DENIED'; END IF; END LOOP;
 FOREACH k IN ARRAY ARRAY['wire_sha256','operation_sha256'] LOOP IF coalesce(s->>k,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37C_C_GLOBAL_REQUEST_DENIED'; END IF; END LOOP;
 FOREACH k IN ARRAY ARRAY['intent_id','event_id','operation_id'] LOOP v:=s->>k; IF coalesce(v,'') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR v='00000000-0000-0000-0000-000000000000' THEN RAISE EXCEPTION 'R37C_C_GLOBAL_REQUEST_DENIED'; END IF; END LOOP;
 op:=(s->>'operation_id')::uuid; iid:=(s->>'intent_id')::uuid; eid:=(s->>'event_id')::uuid;
 IF op IN(iid,eid) OR iid=eid THEN RAISE EXCEPTION 'R37C_C_GLOBAL_REQUEST_DENIED'; END IF;
 IF s->'grant_id'='null'::jsonb THEN IF s->'grant_sha256' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'R37C_C_GLOBAL_REQUEST_DENIED'; END IF;
 ELSE
  IF jsonb_typeof(s->'grant_id') IS DISTINCT FROM 'string' OR jsonb_typeof(s->'grant_sha256') IS DISTINCT FROM 'string' OR coalesce(s->>'grant_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR s->>'grant_id'='00000000-0000-0000-0000-000000000000' OR coalesce(s->>'grant_sha256','') !~ '^[0-9a-f]{64}$' OR s->>'grant_sha256'=s->>'operation_sha256' OR s->>'stage'='consume_intent' THEN RAISE EXCEPTION 'R37C_C_GLOBAL_REQUEST_DENIED'; END IF;
  gid:=(s->>'grant_id')::uuid; IF gid IN(op,iid,eid) THEN RAISE EXCEPTION 'R37C_C_GLOBAL_REQUEST_DENIED'; END IF;
 END IF;
 RETURN s;
END $f$;
CREATE TABLE persona_r37c_delivery.global_reservation_v1(
 operation_id uuid PRIMARY KEY, request jsonb NOT NULL, reserved_at bigint NOT NULL CHECK(reserved_at>0), writer_xid xid8 NOT NULL DEFAULT pg_current_xact_id(),
 CHECK(persona_r37c_delivery.global_request_v1(request)->>'operation_id'=operation_id::text), CHECK(reserved_at<(request->>'expires_at')::bigint)
);
CREATE TABLE persona_r37c_delivery.global_authority_claim_v1(
 claim_id uuid PRIMARY KEY, claim_sha256 text NOT NULL UNIQUE CHECK(claim_sha256~'^[0-9a-f]{64}$'),
 operation_id uuid NOT NULL REFERENCES persona_r37c_delivery.global_reservation_v1(operation_id), claim_kind text NOT NULL CHECK(claim_kind IN ('operation','grant')), UNIQUE(operation_id,claim_kind)
);
ALTER TABLE persona_r37c_delivery.global_reservation_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_delivery.global_reservation_v1 FORCE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_delivery.global_authority_claim_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_delivery.global_authority_claim_v1 FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_read ON persona_r37c_delivery.global_reservation_v1 FOR SELECT TO persona_r37c_delivery_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_r37c_delivery.global_reservation_v1 FOR INSERT TO persona_r37c_delivery_owner_v1 WITH CHECK(true);
CREATE POLICY owner_read ON persona_r37c_delivery.global_authority_claim_v1 FOR SELECT TO persona_r37c_delivery_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_r37c_delivery.global_authority_claim_v1 FOR INSERT TO persona_r37c_delivery_owner_v1 WITH CHECK(true);
CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON persona_r37c_delivery.global_reservation_v1 FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON persona_r37c_delivery.global_reservation_v1 FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON persona_r37c_delivery.global_authority_claim_v1 FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON persona_r37c_delivery.global_authority_claim_v1 FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
CREATE FUNCTION persona_r37c_delivery.global_claim_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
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
END $f$;
CREATE CONSTRAINT TRIGGER global_reservation_guard AFTER INSERT ON persona_r37c_delivery.global_reservation_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.global_claim_guard_v1();
CREATE CONSTRAINT TRIGGER global_claim_guard AFTER INSERT ON persona_r37c_delivery.global_authority_claim_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.global_claim_guard_v1();
CREATE FUNCTION persona_r37c_delivery.reserve_global_operation_v1(raw text,q jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE s jsonb; c jsonb; p jsonb; t jsonb; b jsonb; g jsonb; opkind text; target_keys text[]; n bigint; expected_owner text; BEGIN
 IF current_user<>'persona_r37c_delivery_owner_v1' OR current_setting('transaction_isolation')<>'read committed' OR raw IS NULL OR octet_length(raw)>33554432 THEN RAISE EXCEPTION 'R37C_C_GLOBAL_OWNER_ONLY'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 s:=persona_r37c_delivery.global_request_v1(q);
 IF encode(sha256(convert_to('r37c-global-reservation-command-v1','UTF8')||decode('00','hex')||convert_to(raw,'UTF8')),'hex') IS DISTINCT FROM q->>'command_sha256' THEN RAISE EXCEPTION 'R37C_C_GLOBAL_COMMAND_DIGEST'; END IF;
 c:=raw::jsonb; p:=c->'proof'; t:=p->'target';
 IF persona_r37c_delivery.exact_keys_v1(c,ARRAY['manifest_sha256','proof','prior','attestation','initial_history']) IS DISTINCT FROM true OR c->>'manifest_sha256' IS DISTINCT FROM q->>'manifest_sha256' OR p->>'expires_at' IS DISTINCT FROM q->>'expires_at' OR EXISTS(SELECT 1 FROM unnest(ARRAY['terminal','clearance','dispatch_resume','day_close','execution_authorized']) k WHERE p->k IS DISTINCT FROM 'false'::jsonb) THEN RAISE EXCEPTION 'R37C_C_GLOBAL_COMMAND_DENIED'; END IF;
 target_keys:=ARRAY['deployment','intent_id','approval_id','decision_id','review_id','round_id','world','event_id','wire_sha256','utc_day','source_position','approval_signed_sha256','review_receipt_sha256','seal_validation_sha256','source_observation_sha256','receiver_observation_sha256','stage','observed_state','prior_row_sha256','prior_signed_sha256','reobservation_sha256'];
 expected_owner:=CASE WHEN s->>'stage' IN ('write_source_receipt','attest_source_receipt') THEN 'civilization' ELSE 'persona' END;
 IF persona_r37c_delivery.exact_keys_v1(t,target_keys) IS DISTINCT FROM true OR p->>'owner' IS DISTINCT FROM expected_owner OR p->>'stage' IS DISTINCT FROM s->>'stage' OR persona_r37c_delivery.pick_v1(t,ARRAY['deployment','intent_id','world','event_id','wire_sha256','stage']) IS DISTINCT FROM persona_r37c_delivery.pick_v1(s,ARRAY['deployment','intent_id','world','event_id','wire_sha256','stage']) THEN RAISE EXCEPTION 'R37C_C_GLOBAL_TARGET_DENIED'; END IF;
 opkind:=CASE p->>'mode' WHEN 'normal' THEN 'normal' WHEN 'recovery' THEN 'execute' ELSE NULL END;
 b:=persona_r37c_delivery.proof_body_v1(p->'operation',opkind); n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF persona_r37c_delivery.pick_v1(b,target_keys) IS DISTINCT FROM t OR b->>'operation_id' IS DISTINCT FROM s->>'operation_id' OR p->'operation'->>'signed_sha256' IS DISTINCT FROM s->>'operation_sha256' OR b->>'expires_at' IS DISTINCT FROM q->>'expires_at' OR n<(b->>'issued_at')::bigint OR n>=(b->>'expires_at')::bigint OR (b->>'expires_at')::bigint-(b->>'issued_at')::bigint NOT BETWEEN 1 AND 120 THEN RAISE EXCEPTION 'R37C_C_GLOBAL_OPERATION_DENIED'; END IF;
 IF opkind='execute' THEN
  g:=persona_r37c_delivery.proof_body_v1(p->'recovery_grant','grant');
  IF s->>'grant_id' IS NULL OR persona_r37c_delivery.pick_v1(g,target_keys) IS DISTINCT FROM t OR b->>'grant_id' IS DISTINCT FROM s->>'grant_id' OR g->>'grant_id' IS DISTINCT FROM s->>'grant_id' OR b->>'grant_signed_sha256' IS DISTINCT FROM s->>'grant_sha256' OR p->'recovery_grant'->>'signed_sha256' IS DISTINCT FROM s->>'grant_sha256' OR (b->>'expires_at')::bigint>(g->>'expires_at')::bigint OR (b->>'issued_at')::bigint<(g->>'issued_at')::bigint THEN RAISE EXCEPTION 'R37C_C_GLOBAL_GRANT_DENIED'; END IF;
 ELSE IF s->>'grant_id' IS NOT NULL OR p->'recovery_grant' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'R37C_C_GLOBAL_GRANT_DENIED'; END IF; END IF;
 PERFORM persona_r37c_control.require_pin_v1(s->>'deployment',q->>'manifest_sha256');
 INSERT INTO persona_r37c_delivery.global_reservation_v1(operation_id,request,reserved_at) VALUES((s->>'operation_id')::uuid,q,n);
 INSERT INTO persona_r37c_delivery.global_authority_claim_v1(claim_id,claim_sha256,operation_id,claim_kind) VALUES((s->>'operation_id')::uuid,s->>'operation_sha256',(s->>'operation_id')::uuid,'operation');
 IF s->>'grant_id' IS NOT NULL THEN INSERT INTO persona_r37c_delivery.global_authority_claim_v1(claim_id,claim_sha256,operation_id,claim_kind) VALUES((s->>'grant_id')::uuid,s->>'grant_sha256',(s->>'operation_id')::uuid,'grant'); END IF;
 RETURN q||jsonb_build_object('state','pending','reserved_at',n);
END $f$;
CREATE FUNCTION persona_r37c_delivery.read_global_reservation_v1(q jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE s jsonb; r persona_r37c_delivery.global_reservation_v1%ROWTYPE; st text; n bigint; BEGIN
 IF current_user<>'persona_r37c_delivery_owner_v1' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R37C_C_GLOBAL_OWNER_ONLY'; END IF;
 s:=persona_r37c_delivery.global_request_v1(q);
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 SELECT * INTO r FROM persona_r37c_delivery.global_reservation_v1 x WHERE x.operation_id=(s->>'operation_id')::uuid;
 IF FOUND THEN
  IF r.request IS DISTINCT FROM q THEN st:='conflict'; ELSIF r.writer_xid=pg_current_xact_id() THEN st:='unknown'; ELSE st:='committed'; n:=r.reserved_at; END IF;
 ELSIF EXISTS(SELECT 1 FROM persona_r37c_delivery.global_authority_claim_v1 x WHERE x.claim_id IN((s->>'operation_id')::uuid,(s->>'grant_id')::uuid) OR x.claim_sha256 IN(s->>'operation_sha256',s->>'grant_sha256')) THEN st:='conflict'; ELSE st:='absent'; END IF;
 RETURN q||jsonb_build_object('state',st,'reserved_at',n);
END $f$;
REVOKE ALL ON persona_r37c_delivery.global_reservation_v1,persona_r37c_delivery.global_authority_claim_v1 FROM PUBLIC;
REVOKE ALL ON FUNCTION persona_r37c_delivery.global_request_v1(jsonb),persona_r37c_delivery.global_claim_guard_v1(),persona_r37c_delivery.reserve_global_operation_v1(text,jsonb),persona_r37c_delivery.read_global_reservation_v1(jsonb) FROM PUBLIC;
RESET ROLE;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid IN('persona_r37c_delivery.global_reservation_v1'::regclass,'persona_r37c_delivery.global_authority_claim_v1'::regclass) AND (a.grantee<>c.relowner OR c.relowner<>to_regrole('persona_r37c_delivery_owner_v1') OR NOT c.relrowsecurity OR NOT c.relforcerowsecurity)) OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN('persona_r37c_delivery.global_request_v1(jsonb)'::regprocedure,'persona_r37c_delivery.global_claim_guard_v1()'::regprocedure,'persona_r37c_delivery.reserve_global_operation_v1(text,jsonb)'::regprocedure,'persona_r37c_delivery.read_global_reservation_v1(jsonb)'::regprocedure) AND (a.grantee<>p.proowner OR p.proowner<>to_regrole('persona_r37c_delivery_owner_v1') OR p.prosecdef)) THEN RAISE EXCEPTION 'R37C_C_GLOBAL_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
