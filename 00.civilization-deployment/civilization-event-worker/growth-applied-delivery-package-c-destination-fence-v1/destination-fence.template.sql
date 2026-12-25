-- Owner-only mandatory destination fence. Generated from pinned C v2 originals.
-- The trusted Node verifier checks Ed25519; SQL verifies bytes/links, not cryptographic authenticity.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='30s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR session_user<>current_user OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('server_encoding')<>'UTF8' OR current_setting('transaction_isolation')<>'read committed' OR current_setting('@OS@.r37c_c_destination_fence_install_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_C_FENCE_INSTALL_DENIED'; END IF;
 @LOCKS@
 LOCK TABLE @S@.operation_receipt_v1 IN SHARE ROW EXCLUSIVE MODE;
 IF NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='@OWNER@' AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('@OWNER@') OR roleid=to_regrole('@OWNER@')) OR NOT EXISTS(SELECT 1 FROM pg_namespace WHERE nspname='@S@' AND nspowner=to_regrole('@OWNER@')) THEN RAISE EXCEPTION 'R37C_C_FENCE_OWNER_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM (VALUES @PINS@) AS x(sig,body) WHERE NOT EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid=to_regprocedure(x.sig) AND md5(p.prosrc)=x.body AND p.proowner=to_regrole('@OWNER@') AND NOT p.prosecdef)) OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid='@S@.operation_receipt_v1'::regclass AND tgname='receipt_guard' AND tgenabled='O' AND tgfoid=to_regprocedure('@S@.receipt_guard_v1()') AND tgdeferrable AND tginitdeferred) THEN RAISE EXCEPTION 'R37C_C_FENCE_SOURCE_DENIED'; END IF;
 IF EXISTS(SELECT 1 FROM @S@.operation_receipt_v1) @GLOBAL_EMPTY@ THEN RAISE EXCEPTION 'R37C_C_FENCE_HISTORICAL_IMPORT_REQUIRED'; END IF;
END $gate$;
SET LOCAL ROLE @OWNER@;
CREATE FUNCTION @S@.fence_lock_v1() RETURNS void LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$ BEGIN
 IF current_user<>'@OWNER@' OR current_setting('transaction_isolation')<>'read committed' THEN RAISE EXCEPTION 'R37C_C_FENCE_OWNER_ONLY'; END IF;
 @LOCKS@
 LOCK TABLE @S@.operation_receipt_v1 IN SHARE ROW EXCLUSIVE MODE;
END $f$;
CREATE FUNCTION @S@.fence_proof_body_v1(p jsonb,k text) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE ks text[]; v text; b jsonb; raw bytea; sig bytea; BEGIN
 ks:=CASE k WHEN 'fence' THEN @FENCE_KEYS@ WHEN 'permit' THEN @PERMIT_KEYS@ WHEN 'closure' THEN @CLOSURE_KEYS@ ELSE NULL END;
 v:=CASE k WHEN 'fence' THEN 'r37c-c-destination-fence-v1' WHEN 'permit' THEN 'r37c-c-destination-permit-v1' WHEN 'closure' THEN 'r37c-c-destination-nonexecution-v1' ELSE NULL END;
 IF ks IS NULL OR @S@.exact_keys_v1(p,ARRAY['body','canonical_bytes_hex','signature_hex','signed_sha256']) IS DISTINCT FROM true THEN RAISE EXCEPTION 'R37C_C_FENCE_PROOF_SHAPE'; END IF;
 b:=p->'body';
 IF @S@.exact_keys_v1(b,ks) IS DISTINCT FROM true OR b->>'version' IS DISTINCT FROM v OR b->>'destination' IS DISTINCT FROM '@OS@' OR coalesce(b->>'deployment','') !~ '^[A-Za-z0-9._:-]{1,128}$' OR coalesce(b->>'signing_key_sha256','') !~ '^[0-9a-f]{64}$' OR coalesce(p->>'canonical_bytes_hex','') !~ '^[0-9a-f]+$' OR length(p->>'canonical_bytes_hex') NOT BETWEEN 2 AND 65536 OR length(p->>'canonical_bytes_hex')%2<>0 OR coalesce(p->>'signature_hex','') !~ '^[0-9a-f]{128}$' OR coalesce(p->>'signed_sha256','') !~ '^[0-9a-f]{64}$' OR jsonb_typeof(b->'issued_at') IS DISTINCT FROM 'number' OR jsonb_typeof(b->'expires_at') IS DISTINCT FROM 'number' OR coalesce(b->>'issued_at','') !~ '^[1-9][0-9]{0,15}$' OR coalesce(b->>'expires_at','') !~ '^[1-9][0-9]{0,15}$' OR (b->>'expires_at')::bigint>9007199254740991 OR (b->>'expires_at')::bigint-(b->>'issued_at')::bigint NOT BETWEEN 1 AND 120 THEN RAISE EXCEPTION 'R37C_C_FENCE_PROOF_SHAPE'; END IF;
 raw:=decode(p->>'canonical_bytes_hex','hex'); sig:=decode(p->>'signature_hex','hex');
 IF raw IS DISTINCT FROM convert_to(v,'UTF8')||decode('00','hex')||@S@.vector_v1(b,ks) OR encode(sha256(raw||sig),'hex') IS DISTINCT FROM p->>'signed_sha256' THEN RAISE EXCEPTION 'R37C_C_FENCE_PROOF_BYTES'; END IF;
 RETURN b;
END $f$;
CREATE TABLE @S@.destination_fence_event_v1(
 deployment text NOT NULL, revision bigint NOT NULL CHECK(revision>0), manifest_sha256 text NOT NULL CHECK(manifest_sha256~'^[0-9a-f]{64}$'), enabled boolean NOT NULL, change_ref uuid NOT NULL UNIQUE, fence_sha256 text NOT NULL UNIQUE CHECK(fence_sha256~'^[0-9a-f]{64}$'), proof jsonb NOT NULL, writer_xid xid8 NOT NULL DEFAULT pg_current_xact_id(), PRIMARY KEY(deployment,revision));
CREATE TABLE @S@.destination_attempt_v1(
 operation_id uuid PRIMARY KEY, deployment text NOT NULL, intent_id uuid NOT NULL, stage text NOT NULL CHECK(stage IN (@STAGES@)), event_id uuid NOT NULL, world text NOT NULL, wire_sha256 text NOT NULL CHECK(wire_sha256~'^[0-9a-f]{64}$'),
 permit_id uuid NOT NULL UNIQUE, permit_sha256 text NOT NULL UNIQUE CHECK(permit_sha256~'^[0-9a-f]{64}$'), request jsonb NOT NULL, permit jsonb NOT NULL, command_jsonb_sha256 text NOT NULL CHECK(command_jsonb_sha256~'^[0-9a-f]{64}$'),
 prior_operation_id uuid UNIQUE REFERENCES @S@.destination_attempt_v1(operation_id), state text NOT NULL CHECK(state IN ('executed','nonexecution')), closure_id uuid UNIQUE, closure_sha256 text UNIQUE CHECK(closure_sha256~'^[0-9a-f]{64}$'), closure jsonb, writer_xid xid8 NOT NULL DEFAULT pg_current_xact_id(),
 CHECK(operation_id IS DISTINCT FROM prior_operation_id), CHECK((state='nonexecution')=(closure_id IS NOT NULL AND closure_sha256 IS NOT NULL AND closure IS NOT NULL)), CHECK(state<>'executed' OR (closure_id IS NULL AND closure_sha256 IS NULL AND closure IS NULL)));
CREATE UNIQUE INDEX destination_first_attempt_v1 ON @S@.destination_attempt_v1(deployment,intent_id,stage) WHERE prior_operation_id IS NULL;
CREATE UNIQUE INDEX destination_executed_attempt_v1 ON @S@.destination_attempt_v1(deployment,intent_id,stage) WHERE state='executed';
@TABLE_GUARDS@
CREATE FUNCTION @S@.advance_destination_fence_v1(p jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE b jsonb; r @S@.destination_fence_event_v1%ROWTYPE; n bigint; rev bigint; h text; en boolean; BEGIN
 PERFORM @S@.fence_lock_v1(); b:=@S@.fence_proof_body_v1(p,'fence'); n:=floor(extract(epoch FROM clock_timestamp()))::bigint;
 IF n<(b->>'issued_at')::bigint OR n>=(b->>'expires_at')::bigint OR jsonb_typeof(b->'revision') IS DISTINCT FROM 'number' OR coalesce(b->>'revision','') !~ '^[1-9][0-9]{0,15}$' OR (b->>'revision')::bigint>9007199254740991 OR jsonb_typeof(b->'enabled') IS DISTINCT FROM 'boolean' OR coalesce(b->>'manifest_sha256','') !~ '^[0-9a-f]{64}$' OR coalesce(b->>'change_ref','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR b->>'change_ref'='00000000-0000-0000-0000-000000000000' THEN RAISE EXCEPTION 'R37C_C_FENCE_EVENT_DENIED'; END IF;
 rev:=(b->>'revision')::bigint; h:=b->>'manifest_sha256'; en:=(b->>'enabled')::boolean;
 SELECT * INTO r FROM @S@.destination_fence_event_v1 x WHERE x.deployment=b->>'deployment' ORDER BY x.revision DESC LIMIT 1;
 IF rev IS DISTINCT FROM coalesce(r.revision,0)+1 OR b->>'prior_fence_sha256' IS DISTINCT FROM r.fence_sha256 OR (r.revision IS NOT NULL AND (r.writer_xid=pg_current_xact_id() OR (en AND h=r.manifest_sha256) OR (NOT en AND (NOT r.enabled OR h IS DISTINCT FROM r.manifest_sha256)))) THEN RAISE EXCEPTION 'R37C_C_FENCE_CAS_DENIED'; END IF;
 @PERSONA_PIN@
 INSERT INTO @S@.destination_fence_event_v1(deployment,revision,manifest_sha256,enabled,change_ref,fence_sha256,proof) VALUES(b->>'deployment',rev,h,en,(b->>'change_ref')::uuid,p->>'signed_sha256',p);
 RETURN jsonb_build_object('revision',rev,'fence_sha256',p->>'signed_sha256','enabled',en,'commit_confirmed',false);
END $f$;
-- Reserve -> permit -> local decision. A reservation or permit alone is never a receipt.
CREATE FUNCTION @S@.prepare_destination_attempt_v1(raw text,q jsonb,p jsonb,z jsonb) RETURNS uuid LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE c jsonb; b jsonb; s jsonb; t jsonb; op jsonb; cl jsonb; f @S@.destination_fence_event_v1%ROWTYPE; prev @S@.destination_attempt_v1%ROWTYPE; n bigint; id uuid; pid uuid; st text; expected_q jsonb; BEGIN
 PERFORM @S@.fence_lock_v1(); b:=@S@.fence_proof_body_v1(p,'permit'); n:=floor(extract(epoch FROM clock_timestamp()))::bigint; st:=b->>'stage';
 IF raw IS NULL OR octet_length(raw)>33554432 OR NOT coalesce(st IN (@STAGES@),false) OR coalesce(b->>'operation_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR coalesce(b->>'permit_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' OR coalesce(b->>'fence_revision','') !~ '^[1-9][0-9]{0,15}$' OR coalesce(b->>'reserved_at','') !~ '^[1-9][0-9]{0,15}$' OR coalesce(b->>'reservation_expires_at','') !~ '^[1-9][0-9]{0,15}$' OR (b->>'reserved_at')::bigint>(b->>'issued_at')::bigint OR (b->>'expires_at')::bigint>(b->>'reservation_expires_at')::bigint OR n<(b->>'issued_at')::bigint OR (z IS NULL AND n>=(b->>'expires_at')::bigint) THEN RAISE EXCEPTION 'R37C_C_PERMIT_DENIED'; END IF;
 s:=@S@.pick_v1(b,@SELECTOR_KEYS@); expected_q:=jsonb_build_object('selector',s,'manifest_sha256',b->'manifest_sha256','command_sha256',b->'command_sha256','expires_at',b->'reservation_expires_at');
 IF q IS DISTINCT FROM expected_q OR encode(sha256(convert_to('r37c-global-reservation-command-v1','UTF8')||decode('00','hex')||convert_to(raw,'UTF8')),'hex') IS DISTINCT FROM b->>'command_sha256' THEN RAISE EXCEPTION 'R37C_C_PERMIT_COMMAND_DENIED'; END IF;
 c:=raw::jsonb; t:=c->'proof'->'target'; op:=c->'proof'->'operation'; id:=(b->>'operation_id')::uuid; pid:=(b->>'prior_operation_id')::uuid;
 IF c->>'manifest_sha256' IS DISTINCT FROM b->>'manifest_sha256' OR c->'proof'->>'owner' IS DISTINCT FROM '@OS@' OR c->'proof'->>'stage' IS DISTINCT FROM st OR @S@.pick_v1(t,ARRAY['deployment','intent_id','world','event_id','wire_sha256','stage']) IS DISTINCT FROM @S@.pick_v1(s,ARRAY['deployment','intent_id','world','event_id','wire_sha256','stage']) OR op->'body'->>'operation_id' IS DISTINCT FROM id::text OR op->>'signed_sha256' IS DISTINCT FROM b->>'operation_sha256' OR c->'proof'->'recovery_grant'->'body'->>'grant_id' IS DISTINCT FROM b->>'grant_id' OR c->'proof'->'recovery_grant'->>'signed_sha256' IS DISTINCT FROM b->>'grant_sha256' OR c->'proof'->>'expires_at' IS DISTINCT FROM b->>'reservation_expires_at' THEN RAISE EXCEPTION 'R37C_C_PERMIT_TARGET_DENIED'; END IF;
 @GLOBAL_READ@
 SELECT * INTO f FROM @S@.destination_fence_event_v1 x WHERE x.deployment=b->>'deployment' AND x.revision=(b->>'fence_revision')::bigint;
 IF f.revision IS NULL OR NOT f.enabled OR f.writer_xid=pg_current_xact_id() OR f.fence_sha256 IS DISTINCT FROM b->>'fence_sha256' OR f.manifest_sha256 IS DISTINCT FROM b->>'manifest_sha256' THEN RAISE EXCEPTION 'R37C_C_PERMIT_FENCE_DENIED'; END IF;
 IF z IS NULL AND EXISTS(SELECT 1 FROM @S@.destination_fence_event_v1 x WHERE x.deployment=f.deployment AND x.revision>f.revision) THEN RAISE EXCEPTION 'R37C_C_PERMIT_STALE_FENCE'; END IF;
 IF EXISTS(SELECT 1 FROM @S@.operation_receipt_v1 x WHERE x.operation_id=id OR (x.intent_id=(s->>'intent_id')::uuid AND x.stage=st)) THEN RAISE EXCEPTION 'R37C_C_ATTEMPT_ALREADY_EXECUTED'; END IF;
 SELECT * INTO prev FROM @S@.destination_attempt_v1 x WHERE x.deployment=s->>'deployment' AND x.intent_id=(s->>'intent_id')::uuid AND x.stage=st AND NOT EXISTS(SELECT 1 FROM @S@.destination_attempt_v1 y WHERE y.prior_operation_id=x.operation_id);
 IF prev.operation_id IS DISTINCT FROM pid OR (pid IS NULL AND b->>'prior_nonexecution_sha256' IS NOT NULL) OR (pid IS NOT NULL AND (prev.writer_xid=pg_current_xact_id() OR prev.state<>'nonexecution' OR prev.closure_sha256 IS DISTINCT FROM b->>'prior_nonexecution_sha256' OR b->>'grant_id' IS NULL OR st='consume_intent' OR prev.event_id IS DISTINCT FROM (s->>'event_id')::uuid OR prev.world IS DISTINCT FROM s->>'world' OR prev.wire_sha256 IS DISTINCT FROM s->>'wire_sha256')) THEN RAISE EXCEPTION 'R37C_C_ATTEMPT_LINEAGE_DENIED'; END IF;
 IF z IS NOT NULL THEN cl:=@S@.fence_proof_body_v1(z,'closure'); IF cl->>'deployment' IS DISTINCT FROM b->>'deployment' OR cl->>'operation_id' IS DISTINCT FROM id::text OR cl->>'permit_sha256' IS DISTINCT FROM p->>'signed_sha256' OR n<(cl->>'issued_at')::bigint OR n>=(cl->>'expires_at')::bigint OR (cl->>'issued_at')::bigint<(b->>'issued_at')::bigint OR coalesce(cl->>'closure_id','') !~ '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' THEN RAISE EXCEPTION 'R37C_C_CLOSURE_DENIED'; END IF; END IF;
 INSERT INTO @S@.destination_attempt_v1(operation_id,deployment,intent_id,stage,event_id,world,wire_sha256,permit_id,permit_sha256,request,permit,command_jsonb_sha256,prior_operation_id,state,closure_id,closure_sha256,closure) VALUES(id,s->>'deployment',(s->>'intent_id')::uuid,st,(s->>'event_id')::uuid,s->>'world',s->>'wire_sha256',(b->>'permit_id')::uuid,p->>'signed_sha256',q,p,encode(sha256(convert_to(c::text,'UTF8')),'hex'),pid,CASE WHEN z IS NULL THEN 'executed' ELSE 'nonexecution' END,(cl->>'closure_id')::uuid,z->>'signed_sha256',z);
 RETURN id;
END $f$;
CREATE FUNCTION @S@.record_fenced_stage_v1(raw text,q jsonb,p jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE id uuid; r jsonb; BEGIN id:=@S@.prepare_destination_attempt_v1(raw,q,p,NULL); r:=@S@.record_stage_v1(raw::jsonb); IF r->>'operation_id' IS DISTINCT FROM id::text THEN RAISE EXCEPTION 'R37C_C_ATTEMPT_RESULT_DENIED'; END IF; RETURN r; END $f$;
CREATE FUNCTION @S@.close_unexecuted_stage_v1(raw text,q jsonb,p jsonb,z jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE id uuid; BEGIN IF z IS NULL THEN RAISE EXCEPTION 'R37C_C_CLOSURE_DENIED'; END IF; id:=@S@.prepare_destination_attempt_v1(raw,q,p,z); RETURN jsonb_build_object('operation_id',id,'closure_sha256',z->>'signed_sha256','state','nonexecution','commit_confirmed',false); END $f$;
-- Enforce all receipt insert paths, including the frozen raw owner function.
CREATE FUNCTION @S@.destination_receipt_fence_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE a @S@.destination_attempt_v1%ROWTYPE; f @S@.destination_fence_event_v1%ROWTYPE; b jsonb; BEGIN
 PERFORM @S@.fence_lock_v1();
 SELECT * INTO a FROM @S@.destination_attempt_v1 x WHERE x.operation_id=NEW.operation_id;
 IF a.operation_id IS NULL OR a.writer_xid<>pg_current_xact_id() OR a.state<>'executed' OR a.intent_id IS DISTINCT FROM NEW.intent_id OR a.stage IS DISTINCT FROM NEW.stage OR a.command_jsonb_sha256 IS DISTINCT FROM encode(sha256(convert_to(NEW.command::text,'UTF8')),'hex') OR a.request->'selector'->>'operation_sha256' IS DISTINCT FROM NEW.operation_sha256 OR a.request->'selector'->>'grant_id' IS DISTINCT FROM NEW.grant_id::text OR a.request->'selector'->>'grant_sha256' IS DISTINCT FROM NEW.grant_sha256 OR a.request->>'manifest_sha256' IS DISTINCT FROM NEW.manifest_sha256 THEN RAISE EXCEPTION 'R37C_C_RECEIPT_FENCE_REQUIRED'; END IF;
 b:=a.permit->'body'; SELECT * INTO f FROM @S@.destination_fence_event_v1 x WHERE x.deployment=a.deployment ORDER BY x.revision DESC LIMIT 1;
 IF f.revision IS NULL OR NOT f.enabled OR f.writer_xid=pg_current_xact_id() OR f.fence_sha256 IS DISTINCT FROM b->>'fence_sha256' OR floor(extract(epoch FROM clock_timestamp()))::bigint>=(b->>'expires_at')::bigint THEN RAISE EXCEPTION 'R37C_C_RECEIPT_FENCE_STALE'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER destination_receipt_fence BEFORE INSERT ON @S@.operation_receipt_v1 FOR EACH ROW EXECUTE FUNCTION @S@.destination_receipt_fence_v1();
CREATE FUNCTION @S@.destination_attempt_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE r @S@.operation_receipt_v1%ROWTYPE; BEGIN
 PERFORM @S@.fence_lock_v1(); SELECT * INTO r FROM @S@.operation_receipt_v1 x WHERE x.operation_id=NEW.operation_id;
 IF NEW.writer_xid<>pg_current_xact_id() OR (NEW.state='executed' AND (r.operation_id IS NULL OR r.writer_xid<>NEW.writer_xid OR r.intent_id IS DISTINCT FROM NEW.intent_id OR r.stage IS DISTINCT FROM NEW.stage OR NEW.command_jsonb_sha256 IS DISTINCT FROM encode(sha256(convert_to(r.command::text,'UTF8')),'hex'))) OR (NEW.state='nonexecution' AND r.operation_id IS NOT NULL) THEN RAISE EXCEPTION 'R37C_C_ATTEMPT_ORPHAN'; END IF;
 IF NEW.state='executed' THEN
  IF floor(extract(epoch FROM clock_timestamp()))::bigint>=(NEW.permit->'body'->>'expires_at')::bigint OR NOT EXISTS(SELECT 1 FROM @S@.destination_fence_event_v1 x WHERE x.deployment=NEW.deployment AND x.enabled AND x.fence_sha256=NEW.permit->'body'->>'fence_sha256' AND NOT EXISTS(SELECT 1 FROM @S@.destination_fence_event_v1 y WHERE y.deployment=x.deployment AND y.revision>x.revision)) THEN RAISE EXCEPTION 'R37C_C_ATTEMPT_EXPIRED_OR_STOPPED'; END IF;
 ELSE
  IF floor(extract(epoch FROM clock_timestamp()))::bigint>=(NEW.closure->'body'->>'expires_at')::bigint OR EXISTS(SELECT 1 FROM @S@.operation_receipt_v1 x WHERE x.intent_id=NEW.intent_id AND x.stage=NEW.stage) THEN RAISE EXCEPTION 'R37C_C_CLOSURE_EXPIRED_OR_EXECUTED'; END IF;
 END IF;
 RETURN NULL;
END $f$;
CREATE CONSTRAINT TRIGGER destination_attempt_guard AFTER INSERT ON @S@.destination_attempt_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION @S@.destination_attempt_guard_v1();
CREATE FUNCTION @S@.read_destination_fence_v1(dep text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE r @S@.destination_fence_event_v1%ROWTYPE; BEGIN PERFORM @S@.fence_lock_v1(); SELECT * INTO r FROM @S@.destination_fence_event_v1 x WHERE x.deployment=dep ORDER BY x.revision DESC LIMIT 1; IF r.revision IS NULL THEN RETURN jsonb_build_object('state','absent','proof',NULL); ELSIF r.writer_xid=pg_current_xact_id() THEN RETURN jsonb_build_object('state','unknown','proof',NULL); END IF; RETURN jsonb_build_object('state','committed','proof',r.proof); END $f$;
CREATE FUNCTION @S@.read_destination_attempt_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE r @S@.destination_attempt_v1%ROWTYPE; BEGIN PERFORM @S@.fence_lock_v1(); SELECT * INTO r FROM @S@.destination_attempt_v1 x WHERE x.operation_id=id; IF r.operation_id IS NULL THEN RETURN jsonb_build_object('state','absent','permit',NULL,'closure',NULL); ELSIF r.writer_xid=pg_current_xact_id() THEN RETURN jsonb_build_object('state','unknown','permit',NULL,'closure',NULL); END IF; RETURN jsonb_build_object('state',r.state,'permit',r.permit,'closure',r.closure); END $f$;
REVOKE ALL ON @S@.destination_fence_event_v1,@S@.destination_attempt_v1 FROM PUBLIC;
REVOKE ALL ON FUNCTION @S@.fence_lock_v1(),@S@.fence_proof_body_v1(jsonb,text),@S@.advance_destination_fence_v1(jsonb),@S@.prepare_destination_attempt_v1(text,jsonb,jsonb,jsonb),@S@.record_fenced_stage_v1(text,jsonb,jsonb),@S@.close_unexecuted_stage_v1(text,jsonb,jsonb,jsonb),@S@.destination_receipt_fence_v1(),@S@.destination_attempt_guard_v1(),@S@.read_destination_fence_v1(text),@S@.read_destination_attempt_v1(uuid) FROM PUBLIC;
RESET ROLE;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.oid IN('@S@.destination_fence_event_v1'::regclass,'@S@.destination_attempt_v1'::regclass) AND (a.grantee<>c.relowner OR c.relowner<>to_regrole('@OWNER@') OR NOT c.relrowsecurity OR NOT c.relforcerowsecurity)) OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid IN('@S@.fence_lock_v1()'::regprocedure,'@S@.fence_proof_body_v1(jsonb,text)'::regprocedure,'@S@.advance_destination_fence_v1(jsonb)'::regprocedure,'@S@.prepare_destination_attempt_v1(text,jsonb,jsonb,jsonb)'::regprocedure,'@S@.record_fenced_stage_v1(text,jsonb,jsonb)'::regprocedure,'@S@.close_unexecuted_stage_v1(text,jsonb,jsonb,jsonb)'::regprocedure,'@S@.destination_receipt_fence_v1()'::regprocedure,'@S@.destination_attempt_guard_v1()'::regprocedure,'@S@.read_destination_fence_v1(text)'::regprocedure,'@S@.read_destination_attempt_v1(uuid)'::regprocedure) AND (a.grantee<>p.proowner OR p.proowner<>to_regrole('@OWNER@') OR p.prosecdef)) THEN RAISE EXCEPTION 'R37C_C_FENCE_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
