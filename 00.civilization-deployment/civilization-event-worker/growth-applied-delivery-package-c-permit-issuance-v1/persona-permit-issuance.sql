-- Permanent owner-only issuance ledger; fresh isolated install, not a runtime grant.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='30s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR session_user<>current_user OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('server_encoding')<>'UTF8' OR current_setting('transaction_isolation')<>'read committed' OR current_setting('persona.r37c_c_permit_issuance_install_approved',true) IS DISTINCT FROM 'yes' THEN RAISE EXCEPTION 'R37C_C_ISSUE_INSTALL_DENIED'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 LOCK TABLE persona_r37c_delivery.operation_receipt_v1 IN SHARE ROW EXCLUSIVE MODE;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='persona_r37c_delivery_owner_v1' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('persona_r37c_delivery_owner_v1') OR roleid=to_regrole('persona_r37c_delivery_owner_v1')) OR NOT EXISTS(SELECT 1 FROM pg_namespace WHERE nspname='persona_r37c_delivery' AND nspowner=to_regrole('persona_r37c_delivery_owner_v1')) THEN RAISE EXCEPTION 'R37C_C_ISSUE_OWNER_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES ('persona_r37c_delivery.global_request_v1(jsonb)','4b3c6d1ec8d45ed860cb2a6b764a67d2'),('persona_r37c_delivery.read_global_reservation_v1(jsonb)','df3f71006fde59d182375e20eb0ec438'),('persona_r37c_delivery.fence_lock_v1()','d01d43c9cafa89d205079b6f4ecbeb35'),('persona_r37c_delivery.exact_keys_v1(jsonb,text[])','4889ade4193d7f8cabeff05f9fc09e11'),('persona_r37c_delivery.pick_v1(jsonb,text[])','a5bba94604a58d4b406c15696cf71b46'),('persona_r37c_delivery.vector_v1(jsonb,text[])','26304f35b9fd3460459421b797e07e05'),('persona_r37c_delivery.immutable_v1()','bd3dd6948c81bd215eb51ce5fbaa985d')) x(sig,body) WHERE NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(x.sig) AND md5(p.prosrc)=x.body AND p.proowner=to_regrole('persona_r37c_delivery_owner_v1') AND NOT p.prosecdef)) OR NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure('persona_r37c_control.require_pin_v1(text,text)') AND p.prosecdef AND md5(p.prosrc)='f82463fac95245f560a21445eecdac5b') THEN RAISE EXCEPTION 'R37C_C_ISSUE_SOURCE_DENIED'; END IF;
 -- Existing reservations/attempts have no issuance lineage; never silently import them.
 IF EXISTS(SELECT 1 FROM persona_r37c_delivery.global_reservation_v1) OR EXISTS(SELECT 1 FROM persona_r37c_delivery.operation_receipt_v1) OR EXISTS(SELECT 1 FROM persona_r37c_delivery.destination_attempt_v1) THEN RAISE EXCEPTION 'R37C_C_ISSUE_HISTORICAL_IMPORT_REQUIRED'; END IF;
END $gate$;
SET LOCAL ROLE persona_r37c_delivery_owner_v1;
CREATE TABLE persona_r37c_delivery.permit_issue_claim_v1(
 operation_id uuid PRIMARY KEY REFERENCES persona_r37c_delivery.global_reservation_v1(operation_id),
 permit_id uuid NOT NULL UNIQUE, body jsonb NOT NULL, canonical_sha256 text NOT NULL UNIQUE CHECK(canonical_sha256~'^[0-9a-f]{64}$'),
 claimed_at bigint NOT NULL CHECK(claimed_at>0), writer_xid xid8 NOT NULL DEFAULT pg_current_xact_id());
CREATE TABLE persona_r37c_delivery.permit_issue_record_v1(
 operation_id uuid PRIMARY KEY REFERENCES persona_r37c_delivery.permit_issue_claim_v1(operation_id),
 signed_sha256 text NOT NULL UNIQUE CHECK(signed_sha256~'^[0-9a-f]{64}$'), proof jsonb NOT NULL,
 issued_recorded_at bigint NOT NULL CHECK(issued_recorded_at>0), writer_xid xid8 NOT NULL DEFAULT pg_current_xact_id());
ALTER TABLE persona_r37c_delivery.permit_issue_claim_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_delivery.permit_issue_claim_v1 FORCE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_delivery.permit_issue_record_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_delivery.permit_issue_record_v1 FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_read ON persona_r37c_delivery.permit_issue_claim_v1 FOR SELECT TO persona_r37c_delivery_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_r37c_delivery.permit_issue_claim_v1 FOR INSERT TO persona_r37c_delivery_owner_v1 WITH CHECK(true);
CREATE POLICY owner_read ON persona_r37c_delivery.permit_issue_record_v1 FOR SELECT TO persona_r37c_delivery_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_r37c_delivery.permit_issue_record_v1 FOR INSERT TO persona_r37c_delivery_owner_v1 WITH CHECK(true);
CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON persona_r37c_delivery.permit_issue_claim_v1 FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON persona_r37c_delivery.permit_issue_claim_v1 FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON persona_r37c_delivery.permit_issue_record_v1 FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON persona_r37c_delivery.permit_issue_record_v1 FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
-- Same byte contract as fence.mjs, but accepts both destinations. No SQL Ed25519 verification.
CREATE FUNCTION persona_r37c_delivery.issue_permit_bytes_v1(q jsonb,b jsonb) RETURNS bytea LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE s jsonb; r jsonb; ks text[]:=ARRAY['version','destination','deployment','signing_key_sha256','intent_id','world','event_id','wire_sha256','stage','operation_id','operation_sha256','grant_id','grant_sha256','manifest_sha256','command_sha256','reservation_expires_at','reserved_at','fence_revision','fence_sha256','permit_id','prior_operation_id','prior_nonexecution_sha256','issued_at','expires_at']; sk text[]:=ARRAY['deployment','intent_id','world','event_id','wire_sha256','stage','operation_id','operation_sha256','grant_id','grant_sha256']; k text; n bigint; BEGIN
 PERFORM persona_r37c_delivery.fence_lock_v1(); s:=persona_r37c_delivery.global_request_v1(q); r:=persona_r37c_delivery.read_global_reservation_v1(q);
 IF r->>'state' IS DISTINCT FROM 'committed' OR persona_r37c_delivery.exact_keys_v1(b,ks) IS DISTINCT FROM true OR b->>'version' IS DISTINCT FROM 'r37c-c-destination-permit-v1' OR persona_r37c_delivery.pick_v1(b,sk) IS DISTINCT FROM s OR b->>'manifest_sha256' IS DISTINCT FROM q->>'manifest_sha256' OR b->>'command_sha256' IS DISTINCT FROM q->>'command_sha256' OR b->'reservation_expires_at' IS DISTINCT FROM q->'expires_at' OR b->'reserved_at' IS DISTINCT FROM r->'reserved_at' THEN RAISE EXCEPTION 'R37C_C_ISSUE_RESERVATION_DENIED'; END IF;
 IF b->>'destination' IS DISTINCT FROM (CASE WHEN s->>'stage' IN ('write_source_receipt','attest_source_receipt') THEN 'civilization' ELSE 'persona' END) THEN RAISE EXCEPTION 'R37C_C_ISSUE_DESTINATION_DENIED'; END IF;
 FOREACH k IN ARRAY ARRAY['signing_key_sha256','fence_sha256'] LOOP IF jsonb_typeof(b->k) IS DISTINCT FROM 'string' OR coalesce(b->>k,'') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37C_C_ISSUE_SHAPE_DENIED'; END IF; END LOOP;
 FOREACH k IN ARRAY ARRAY['reserved_at','reservation_expires_at','fence_revision','issued_at','expires_at'] LOOP IF jsonb_typeof(b->k) IS DISTINCT FROM 'number' OR coalesce(b->>k,'') !~ '^[1-9][0-9]{0,15}$' OR (b->>k)::bigint>9007199254740991 THEN RAISE EXCEPTION 'R37C_C_ISSUE_SHAPE_DENIED'; END IF; END LOOP;
 IF jsonb_typeof(b->'permit_id') IS DISTINCT FROM 'string' OR coalesce(b->>'permit_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR b->>'permit_id'='00000000-0000-0000-0000-000000000000' OR b->>'permit_id' IN(b->>'operation_id',b->>'grant_id',b->>'intent_id',b->>'event_id') THEN RAISE EXCEPTION 'R37C_C_ISSUE_SHAPE_DENIED'; END IF;
 IF b->'prior_operation_id'='null'::jsonb THEN IF b->'prior_nonexecution_sha256' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'R37C_C_ISSUE_PRIOR_DENIED'; END IF;
 ELSE IF b->>'grant_id' IS NULL OR b->>'stage'='consume_intent' OR jsonb_typeof(b->'prior_operation_id') IS DISTINCT FROM 'string' OR coalesce(b->>'prior_operation_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR b->>'prior_operation_id'='00000000-0000-0000-0000-000000000000' OR b->>'prior_operation_id' IN(b->>'operation_id',b->>'grant_id',b->>'permit_id',b->>'intent_id',b->>'event_id') OR jsonb_typeof(b->'prior_nonexecution_sha256') IS DISTINCT FROM 'string' OR coalesce(b->>'prior_nonexecution_sha256','') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37C_C_ISSUE_PRIOR_DENIED'; END IF; END IF;
 n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF (b->>'issued_at')::bigint<(b->>'reserved_at')::bigint OR n<(b->>'issued_at')::bigint OR n>=(b->>'expires_at')::bigint OR (b->>'expires_at')::bigint-(b->>'issued_at')::bigint NOT BETWEEN 1 AND 120 OR (b->>'expires_at')::bigint>(q->>'expires_at')::bigint THEN RAISE EXCEPTION 'R37C_C_ISSUE_TIME_DENIED'; END IF;
 PERFORM persona_r37c_control.require_pin_v1(s->>'deployment',q->>'manifest_sha256');
 RETURN convert_to('r37c-c-destination-permit-v1','UTF8')||decode('00','hex')||persona_r37c_delivery.vector_v1(b,ks);
END $f$;
CREATE FUNCTION persona_r37c_delivery.issue_claim_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE q jsonb; raw bytea; BEGIN
 PERFORM persona_r37c_delivery.fence_lock_v1(); SELECT request INTO STRICT q FROM persona_r37c_delivery.global_reservation_v1 r WHERE r.operation_id=NEW.operation_id;
 raw:=persona_r37c_delivery.issue_permit_bytes_v1(q,NEW.body);
 IF NEW.operation_id::text IS DISTINCT FROM NEW.body->>'operation_id' OR NEW.permit_id::text IS DISTINCT FROM NEW.body->>'permit_id' OR NEW.writer_xid IS DISTINCT FROM pg_current_xact_id() OR NEW.canonical_sha256 IS DISTINCT FROM encode(sha256(raw),'hex') OR NEW.claimed_at<(NEW.body->>'issued_at')::bigint OR NEW.claimed_at>floor(extract(epoch FROM clock_timestamp()))::bigint THEN RAISE EXCEPTION 'R37C_C_ISSUE_CLAIM_DENIED'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER issue_claim_guard BEFORE INSERT ON persona_r37c_delivery.permit_issue_claim_v1 FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.issue_claim_guard_v1();
CREATE FUNCTION persona_r37c_delivery.issue_record_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE q jsonb; c persona_r37c_delivery.permit_issue_claim_v1%ROWTYPE; raw bytea; p jsonb:=NEW.proof; BEGIN
 PERFORM persona_r37c_delivery.fence_lock_v1(); SELECT * INTO STRICT c FROM persona_r37c_delivery.permit_issue_claim_v1 x WHERE x.operation_id=NEW.operation_id;
 SELECT request INTO STRICT q FROM persona_r37c_delivery.global_reservation_v1 r WHERE r.operation_id=NEW.operation_id;
 raw:=persona_r37c_delivery.issue_permit_bytes_v1(q,c.body);
 IF c.writer_xid=pg_current_xact_id() OR NEW.writer_xid IS DISTINCT FROM pg_current_xact_id() OR persona_r37c_delivery.exact_keys_v1(p,ARRAY['body','canonical_bytes_hex','signature_hex','signed_sha256']) IS DISTINCT FROM true OR p->'body' IS DISTINCT FROM c.body OR p->>'canonical_bytes_hex' IS DISTINCT FROM encode(raw,'hex') OR coalesce(p->>'signature_hex','') !~ '^[0-9a-f]{128}$' OR p->>'signed_sha256' IS DISTINCT FROM encode(sha256(raw||decode(p->>'signature_hex','hex')),'hex') OR NEW.signed_sha256 IS DISTINCT FROM p->>'signed_sha256' OR NEW.issued_recorded_at<c.claimed_at OR NEW.issued_recorded_at>floor(extract(epoch FROM clock_timestamp()))::bigint THEN RAISE EXCEPTION 'R37C_C_ISSUE_RECORD_DENIED'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER issue_record_guard BEFORE INSERT ON persona_r37c_delivery.permit_issue_record_v1 FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.issue_record_guard_v1();
-- Repeat the checks at COMMIT: do not release expired proof or bypass current pin.
CREATE FUNCTION persona_r37c_delivery.issue_commit_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE q jsonb; b jsonb; BEGIN
 PERFORM persona_r37c_delivery.fence_lock_v1(); SELECT request INTO STRICT q FROM persona_r37c_delivery.global_reservation_v1 r WHERE r.operation_id=NEW.operation_id;
 SELECT body INTO STRICT b FROM persona_r37c_delivery.permit_issue_claim_v1 c WHERE c.operation_id=NEW.operation_id;
 PERFORM persona_r37c_delivery.issue_permit_bytes_v1(q,b); RETURN NULL;
END $f$;
CREATE CONSTRAINT TRIGGER issue_claim_commit_guard AFTER INSERT ON persona_r37c_delivery.permit_issue_claim_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.issue_commit_guard_v1();
CREATE CONSTRAINT TRIGGER issue_record_commit_guard AFTER INSERT ON persona_r37c_delivery.permit_issue_record_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.issue_commit_guard_v1();
CREATE FUNCTION persona_r37c_delivery.claim_permit_issue_v1(q jsonb,b jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE raw bytea; BEGIN raw:=persona_r37c_delivery.issue_permit_bytes_v1(q,b);
 INSERT INTO persona_r37c_delivery.permit_issue_claim_v1(operation_id,permit_id,body,canonical_sha256,claimed_at) VALUES((b->>'operation_id')::uuid,(b->>'permit_id')::uuid,b,encode(sha256(raw),'hex'),floor(extract(epoch FROM clock_timestamp()))::bigint);
 RETURN jsonb_build_object('operation_id',b->>'operation_id','state','pending_claim'); END $f$;
CREATE FUNCTION persona_r37c_delivery.record_permit_issue_v1(q jsonb,p jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE raw bytea; BEGIN raw:=persona_r37c_delivery.issue_permit_bytes_v1(q,p->'body');
 INSERT INTO persona_r37c_delivery.permit_issue_record_v1(operation_id,signed_sha256,proof,issued_recorded_at) VALUES((p->'body'->>'operation_id')::uuid,p->>'signed_sha256',p,floor(extract(epoch FROM clock_timestamp()))::bigint);
 RETURN jsonb_build_object('operation_id',p->'body'->>'operation_id','state','pending_issue'); END $f$;
CREATE FUNCTION persona_r37c_delivery.read_permit_issue_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE c persona_r37c_delivery.permit_issue_claim_v1%ROWTYPE; r persona_r37c_delivery.permit_issue_record_v1%ROWTYPE; BEGIN
 PERFORM persona_r37c_delivery.fence_lock_v1(); SELECT * INTO c FROM persona_r37c_delivery.permit_issue_claim_v1 x WHERE x.operation_id=id;
 IF NOT FOUND THEN RETURN jsonb_build_object('state','absent','body',NULL,'proof',NULL); END IF;
 SELECT * INTO r FROM persona_r37c_delivery.permit_issue_record_v1 x WHERE x.operation_id=id;
 IF c.writer_xid=pg_current_xact_id() OR r.writer_xid=pg_current_xact_id() THEN RETURN jsonb_build_object('state','unknown','body',NULL,'proof',NULL); END IF;
 IF r.operation_id IS NULL THEN RETURN jsonb_build_object('state','claimed','body',c.body,'proof',NULL); END IF;
 RETURN jsonb_build_object('state','issued','body',c.body,'proof',r.proof);
END $f$;
-- A durable send claim is separate from issuance and from the actual stage receipt.
-- Claim is never deleted on timeout, missing receipt, or process restart.
CREATE TABLE persona_r37c_delivery.permit_dispatch_claim_v1(
 operation_id uuid PRIMARY KEY REFERENCES persona_r37c_delivery.permit_issue_record_v1(operation_id),
 signed_sha256 text NOT NULL UNIQUE CHECK(signed_sha256~'^[0-9a-f]{64}$'),
 claimed_at bigint NOT NULL CHECK(claimed_at>0), writer_xid xid8 NOT NULL DEFAULT pg_current_xact_id());
ALTER TABLE persona_r37c_delivery.permit_dispatch_claim_v1 ENABLE ROW LEVEL SECURITY;
ALTER TABLE persona_r37c_delivery.permit_dispatch_claim_v1 FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_read ON persona_r37c_delivery.permit_dispatch_claim_v1 FOR SELECT TO persona_r37c_delivery_owner_v1 USING(true);
CREATE POLICY owner_insert ON persona_r37c_delivery.permit_dispatch_claim_v1 FOR INSERT TO persona_r37c_delivery_owner_v1 WITH CHECK(true);
CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON persona_r37c_delivery.permit_dispatch_claim_v1 FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON persona_r37c_delivery.permit_dispatch_claim_v1 FOR EACH STATEMENT EXECUTE FUNCTION persona_r37c_delivery.immutable_v1();
CREATE FUNCTION persona_r37c_delivery.dispatch_claim_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE q jsonb; r persona_r37c_delivery.permit_issue_record_v1%ROWTYPE; BEGIN
 PERFORM persona_r37c_delivery.fence_lock_v1(); SELECT * INTO STRICT r FROM persona_r37c_delivery.permit_issue_record_v1 x WHERE x.operation_id=NEW.operation_id;
 SELECT request INTO STRICT q FROM persona_r37c_delivery.global_reservation_v1 x WHERE x.operation_id=NEW.operation_id;
 PERFORM persona_r37c_delivery.issue_permit_bytes_v1(q,r.proof->'body');
 IF r.writer_xid=pg_current_xact_id() OR NEW.writer_xid IS DISTINCT FROM pg_current_xact_id() OR NEW.signed_sha256 IS DISTINCT FROM r.signed_sha256 OR NEW.claimed_at<r.issued_recorded_at OR NEW.claimed_at>floor(extract(epoch FROM clock_timestamp()))::bigint THEN RAISE EXCEPTION 'R37C_C_DISPATCH_CLAIM_DENIED'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER dispatch_claim_guard BEFORE INSERT ON persona_r37c_delivery.permit_dispatch_claim_v1 FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.dispatch_claim_guard_v1();
CREATE CONSTRAINT TRIGGER dispatch_claim_commit_guard AFTER INSERT ON persona_r37c_delivery.permit_dispatch_claim_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION persona_r37c_delivery.issue_commit_guard_v1();
CREATE FUNCTION persona_r37c_delivery.claim_permit_dispatch_v1(q jsonb,p jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE r persona_r37c_delivery.permit_issue_record_v1%ROWTYPE; id uuid; BEGIN
 PERFORM persona_r37c_delivery.issue_permit_bytes_v1(q,p->'body'); id:=(p->'body'->>'operation_id')::uuid;
 SELECT * INTO STRICT r FROM persona_r37c_delivery.permit_issue_record_v1 x WHERE x.operation_id=id;
 IF r.writer_xid=pg_current_xact_id() OR r.proof IS DISTINCT FROM p THEN RAISE EXCEPTION 'R37C_C_DISPATCH_ISSUE_DENIED'; END IF;
 INSERT INTO persona_r37c_delivery.permit_dispatch_claim_v1(operation_id,signed_sha256,claimed_at) VALUES(id,r.signed_sha256,floor(extract(epoch FROM clock_timestamp()))::bigint);
 RETURN jsonb_build_object('operation_id',id::text,'state','pending_dispatch'); END $f$;
CREATE FUNCTION persona_r37c_delivery.read_permit_dispatch_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE r persona_r37c_delivery.permit_dispatch_claim_v1%ROWTYPE; BEGIN
 PERFORM persona_r37c_delivery.fence_lock_v1(); SELECT * INTO r FROM persona_r37c_delivery.permit_dispatch_claim_v1 x WHERE x.operation_id=id;
 IF NOT FOUND THEN RETURN jsonb_build_object('state','absent','signed_sha256',NULL); END IF;
 IF r.writer_xid=pg_current_xact_id() THEN RETURN jsonb_build_object('state','unknown','signed_sha256',NULL); END IF;
 RETURN jsonb_build_object('state','claimed','signed_sha256',r.signed_sha256); END $f$;
REVOKE ALL ON persona_r37c_delivery.permit_issue_claim_v1,persona_r37c_delivery.permit_issue_record_v1,persona_r37c_delivery.permit_dispatch_claim_v1 FROM PUBLIC;
REVOKE ALL ON FUNCTION persona_r37c_delivery.issue_permit_bytes_v1(jsonb,jsonb),persona_r37c_delivery.issue_claim_guard_v1(),persona_r37c_delivery.issue_record_guard_v1(),persona_r37c_delivery.issue_commit_guard_v1(),persona_r37c_delivery.claim_permit_issue_v1(jsonb,jsonb),persona_r37c_delivery.record_permit_issue_v1(jsonb,jsonb),persona_r37c_delivery.read_permit_issue_v1(uuid),persona_r37c_delivery.dispatch_claim_guard_v1(),persona_r37c_delivery.claim_permit_dispatch_v1(jsonb,jsonb),persona_r37c_delivery.read_permit_dispatch_v1(uuid) FROM PUBLIC;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid IN('persona_r37c_delivery.permit_issue_claim_v1'::regclass,'persona_r37c_delivery.permit_issue_record_v1'::regclass,'persona_r37c_delivery.permit_dispatch_claim_v1'::regclass) AND (a.grantee<>c.relowner OR c.relowner<>current_user::regrole OR NOT c.relrowsecurity OR NOT c.relforcerowsecurity)) OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN('persona_r37c_delivery.issue_permit_bytes_v1(jsonb,jsonb)'::regprocedure,'persona_r37c_delivery.issue_claim_guard_v1()'::regprocedure,'persona_r37c_delivery.issue_record_guard_v1()'::regprocedure,'persona_r37c_delivery.issue_commit_guard_v1()'::regprocedure,'persona_r37c_delivery.claim_permit_issue_v1(jsonb,jsonb)'::regprocedure,'persona_r37c_delivery.record_permit_issue_v1(jsonb,jsonb)'::regprocedure,'persona_r37c_delivery.read_permit_issue_v1(uuid)'::regprocedure,'persona_r37c_delivery.dispatch_claim_guard_v1()'::regprocedure,'persona_r37c_delivery.claim_permit_dispatch_v1(jsonb,jsonb)'::regprocedure,'persona_r37c_delivery.read_permit_dispatch_v1(uuid)'::regprocedure) AND (a.grantee<>p.proowner OR p.proowner<>current_user::regrole OR p.prosecdef)) THEN RAISE EXCEPTION 'R37C_C_ISSUE_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
