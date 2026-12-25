// Deterministic migrations from the frozen byte contracts. Do not run on production.
import fs from 'node:fs';
import {chainKeys} from '../growth-applied-delivery-sealed-contract-v1/consumption-chain.mjs';
import {operationKeys} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
const common=chainKeys.intent.slice(2,-1),target=[...common,'stage','observed_state','prior_row_sha256','prior_signed_sha256','reobservation_sha256'];
const arr=a=>`ARRAY[${a.map(x=>`'${x}'`).join(',')}]::text[]`;
const version={intent:'persona-applied-delivery-consumption-intent-v1',source:'civilization-applied-delivery-source-receipt-v1',completion:'persona-applied-delivery-completion-v1'};
const versions={normal:'persona-applied-delivery-consume-operation-v1',grant:'persona-applied-delivery-recovery-grant-v1',execute:'persona-applied-delivery-recovery-operation-v1'};
const all=[['consume_intent','intent','consumption_intent_v1'],['attest_intent','intent','intent_attestation_v1'],['write_source_receipt','source','source_receipt_v1'],['attest_source_receipt','source','source_attestation_v1'],['write_completion','completion','completion_v1'],['attest_completion','completion','completion_attestation_v1']];
function ddl(os){const persona=os==='persona',s=os+'_r37c_delivery',o=s+'_owner_v1',items=all.filter((_,i)=>persona?i<2||i>3:i===2||i===3),kinds=persona?['intent','completion']:['source'];const rowTable=k=>all.find(x=>x[1]===k)[2],attTable=k=>all.find(x=>x[1]===k&&x[0].startsWith('attest'))[2];const base=`-- GENERATED from frozen C stage and chain contracts. Owner storage only; NOT a runtime admission API.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='30s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR session_user<>current_user OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('transaction_isolation')<>'read committed' OR current_setting('${os}.r37c_c_storage_install_approved',true) IS DISTINCT FROM 'yes' OR to_regnamespace('${s}') IS NOT NULL OR to_regrole('${o}') IS NOT NULL THEN RAISE EXCEPTION 'R37C_C_INSTALL_DENIED'; END IF;
 ${persona?`PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 IF NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_r37c_control.require_pin_v1(text,text)') AND prosecdef AND md5(prosrc)='f82463fac95245f560a21445eecdac5b') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_applied_delivery_admin.prepare_approval_row_v2()') AND proowner=to_regrole('persona_applied_delivery_storage_owner_v1') AND NOT prosecdef AND md5(prosrc)='29b011334a4963475e60b8d29a6db225') OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('persona_applied_delivery_admin.prepare_review_row_v2()') AND proowner=to_regrole('persona_applied_delivery_storage_owner_v1') AND NOT prosecdef AND md5(prosrc)='a8f071c053e51e17b660730d261cc3f3') THEN RAISE EXCEPTION 'R37C_C_SEALED_BASELINE_DENIED'; END IF;
 IF (SELECT count(*) FROM pg_class WHERE oid IN(to_regclass('persona_applied_delivery_admin.applied_delivery_review_v1'),to_regclass('persona_applied_delivery_admin.applied_delivery_approval_v1')) AND relowner=to_regrole('persona_applied_delivery_storage_owner_v1') AND relrowsecurity AND relforcerowsecurity AND relkind='r')<>2 OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid=to_regclass('persona_applied_delivery_admin.applied_delivery_approval_v1') AND tgname='prepare_insert' AND tgenabled='O' AND tgfoid=to_regprocedure('persona_applied_delivery_admin.prepare_approval_row_v2()')) OR NOT EXISTS(SELECT 1 FROM pg_trigger WHERE tgrelid=to_regclass('persona_applied_delivery_admin.applied_delivery_review_v1') AND tgname='prepare_insert' AND tgenabled='O' AND tgfoid=to_regprocedure('persona_applied_delivery_admin.prepare_review_row_v2()')) THEN RAISE EXCEPTION 'R37C_C_SEALED_TABLE_DENIED'; END IF;`:''}
END $gate$;
CREATE ROLE ${o} NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
CREATE SCHEMA ${s} AUTHORIZATION ${o};
REVOKE ALL ON SCHEMA ${s} FROM PUBLIC;
${persona?`-- Limited FK and owner-read bridge only. No table SELECT or runtime grant.
GRANT USAGE ON SCHEMA persona_applied_delivery_admin,persona_r37c_control TO ${o};
GRANT REFERENCES(approval_id) ON persona_applied_delivery_admin.applied_delivery_approval_v1 TO ${o};
GRANT EXECUTE ON FUNCTION persona_r37c_control.require_pin_v1(text,text) TO ${o};
SET LOCAL ROLE persona_applied_delivery_storage_owner_v1;
CREATE FUNCTION persona_applied_delivery_admin.c_read_sealed_approval_v1(p_id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE a persona_applied_delivery_admin.applied_delivery_approval_v1%ROWTYPE; r persona_applied_delivery_admin.applied_delivery_review_v1%ROWTYPE;
BEGIN
 IF current_user<>'persona_applied_delivery_storage_owner_v1' OR p_id IS NULL THEN RAISE EXCEPTION 'R37C_C_APPROVAL_OWNER_ONLY' USING ERRCODE='42501'; END IF;
 PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);
 SELECT * INTO STRICT a FROM persona_applied_delivery_admin.applied_delivery_approval_v1 WHERE approval_id=p_id;
 SELECT * INTO STRICT r FROM persona_applied_delivery_admin.applied_delivery_review_v1 WHERE review_id=a.review_id;
 IF r.seal_validation_bytes IS NULL OR a.body->>'seal_validation_sha256' IS NULL OR r.review_receipt_sha256 IS DISTINCT FROM a.review_receipt_sha256 THEN RAISE EXCEPTION 'R37C_C_SEALED_APPROVAL_DENIED'; END IF;
 RETURN jsonb_build_object('approval_recorded_at',floor(extract(epoch FROM a.recorded_at))::bigint,'approval_body',a.body,'review_body',r.body,'storedApproval',jsonb_build_object('approval_id',a.approval_id,'decision_id',a.decision_id,'review_id',a.review_id,'review_receipt_sha256',encode(a.review_receipt_sha256,'hex'),'canonical_bytes_hex',encode(a.canonical_bytes,'hex'),'signature_hex',encode(a.signature_bytes,'hex'),'signed_sha256',encode(a.signed_sha256,'hex')),'storedReview',jsonb_build_object('review_id',r.review_id,'canonical_bytes_hex',encode(r.canonical_bytes,'hex'),'signature_hex',encode(r.signature_bytes,'hex'),'source_envelope_hex',encode(r.source_envelope_bytes,'hex'),'receiver_envelope_hex',encode(r.receiver_envelope_bytes,'hex'),'seal_validation_hex',encode(r.seal_validation_bytes,'hex'),'signed_sha256',encode(r.signed_sha256,'hex'),'review_receipt_sha256',encode(r.review_receipt_sha256,'hex')));
END $f$;
REVOKE ALL ON FUNCTION persona_applied_delivery_admin.c_read_sealed_approval_v1(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION persona_applied_delivery_admin.c_read_sealed_approval_v1(uuid) TO ${o};
RESET ROLE;`:''}
SET LOCAL ROLE ${o};
CREATE FUNCTION ${s}.exact_keys_v1(b jsonb,k text[]) RETURNS boolean LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$ SELECT CASE WHEN jsonb_typeof(b)='object' THEN b ?& k AND (SELECT count(*) FROM jsonb_object_keys(b))=cardinality(k) ELSE false END $f$;
CREATE FUNCTION ${s}.pick_v1(b jsonb,k text[]) RETURNS jsonb LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$ SELECT jsonb_object_agg(x,b->x) FROM unnest(k) AS x $f$;
CREATE FUNCTION ${s}.vector_v1(b jsonb,k text[]) RETURNS bytea LANGUAGE sql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$ SELECT convert_to('['||string_agg((b->x.key)::text,',' ORDER BY x.ord)||']','UTF8') FROM unnest(k) WITH ORDINALITY x(key,ord) $f$;
CREATE FUNCTION ${s}.row_digest_v1(k text,b jsonb) RETURNS text LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE keys text[]; BEGIN
 keys:=CASE k ${Object.keys(chainKeys).map(k=>`WHEN '${k}' THEN ${arr(chainKeys[k].slice(2))}`).join(' ')} ELSE NULL END;
 IF keys IS NULL OR ${s}.exact_keys_v1(b,keys) IS DISTINCT FROM true THEN RAISE EXCEPTION 'R37C_C_ROW_SHAPE'; END IF;
 RETURN encode(sha256(convert_to('r37c-committed-row-v1','UTF8')||decode('00','hex')||convert_to('['||to_jsonb(k)::text||','||substring(convert_from(${s}.vector_v1(b,keys),'UTF8') FROM 2),'UTF8')),'hex');
END $f$;
CREATE FUNCTION ${s}.proof_body_v1(p jsonb,k text) RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE keys text[]; v text; b jsonb; raw bytea; sig bytea; BEGIN
 keys:=CASE k ${Object.keys(operationKeys).map(k=>`WHEN '${k}' THEN ${arr(operationKeys[k])}`).join(' ')} ${Object.keys(chainKeys).map(k=>`WHEN '${k}' THEN ${arr(chainKeys[k])}`).join(' ')} ELSE NULL END;
 v:=CASE k ${Object.entries({...versions,...version}).map(([k,v])=>`WHEN '${k}' THEN '${v}'`).join(' ')} ELSE NULL END;
 IF keys IS NULL OR ${s}.exact_keys_v1(p,${arr(['body','canonical_bytes_hex','signature_hex','signed_sha256'])}) IS DISTINCT FROM true THEN RAISE EXCEPTION 'R37C_C_PROOF_SHAPE'; END IF;
 b:=p->'body';
 IF ${s}.exact_keys_v1(b,keys) IS DISTINCT FROM true OR b->>'version' IS DISTINCT FROM v OR coalesce(p->>'canonical_bytes_hex','') !~ '^[0-9a-f]+$' OR length(p->>'canonical_bytes_hex') NOT BETWEEN 2 AND 65536 OR length(p->>'canonical_bytes_hex')%2<>0 OR coalesce(p->>'signature_hex','') !~ '^[0-9a-f]{128}$' OR coalesce(p->>'signed_sha256','') !~ '^[0-9a-f]{64}$' THEN RAISE EXCEPTION 'R37C_C_PROOF_SHAPE'; END IF;
 raw:=decode(p->>'canonical_bytes_hex','hex'); sig:=decode(p->>'signature_hex','hex');
 IF raw IS DISTINCT FROM convert_to(v,'UTF8')||decode('00','hex')||${s}.vector_v1(b,keys) OR encode(sha256(raw||sig),'hex') IS DISTINCT FROM p->>'signed_sha256' THEN RAISE EXCEPTION 'R37C_C_PROOF_BYTES'; END IF;
 RETURN b;
END $f$;
CREATE TABLE ${s}.operation_receipt_v1(
 operation_id uuid PRIMARY KEY, intent_id uuid NOT NULL, stage text NOT NULL CHECK(stage IN (${items.map(x=>`'${x[0]}'`).join(',')})),
 operation_sha256 text NOT NULL UNIQUE CHECK(operation_sha256~'^[0-9a-f]{64}$'), grant_id uuid UNIQUE, grant_sha256 text UNIQUE CHECK(grant_sha256~'^[0-9a-f]{64}$'),
 manifest_sha256 text NOT NULL CHECK(manifest_sha256~'^[0-9a-f]{64}$'), command jsonb NOT NULL, writer_xid xid8 NOT NULL DEFAULT pg_current_xact_id(), recorded_at bigint NOT NULL CHECK(recorded_at>0),
 CHECK((grant_id IS NULL)=(grant_sha256 IS NULL)), CHECK(operation_id IS DISTINCT FROM grant_id), UNIQUE(intent_id,stage), UNIQUE(operation_id,intent_id,stage)
);
`;
const tables=items.map(([stage,k,t])=>{const att=stage.startsWith('attest'),first=stage==='consume_intent'||stage==='write_source_receipt';return `CREATE TABLE ${s}.${t}(
 intent_id uuid PRIMARY KEY ${att?`REFERENCES ${s}.${rowTable(k)}(intent_id)`:k==='completion'?`REFERENCES ${s}.intent_attestation_v1(intent_id)`:''}, operation_id uuid NOT NULL UNIQUE,
 stage text GENERATED ALWAYS AS ('${stage}'::text) STORED,
 ${att?`body jsonb NOT NULL, canonical_bytes bytea NOT NULL, signature_bytes bytea NOT NULL CHECK(octet_length(signature_bytes)=64), signed_sha256 text NOT NULL UNIQUE CHECK(signed_sha256~'^[0-9a-f]{64}$'), CHECK(signed_sha256=encode(sha256(canonical_bytes||signature_bytes),'hex')), CHECK(body->>'intent_id'=intent_id::text),`: `body jsonb NOT NULL, row_sha256 text NOT NULL UNIQUE CHECK(row_sha256~'^[0-9a-f]{64}$'), CHECK(row_sha256=${s}.row_digest_v1('${k}',body)), CHECK(body->>'intent_id'=intent_id::text), ${first?`approval_id uuid NOT NULL UNIQUE ${persona?`REFERENCES persona_applied_delivery_admin.applied_delivery_approval_v1(approval_id)`:''}, decision_id uuid NOT NULL UNIQUE, world text NOT NULL, event_id uuid NOT NULL, UNIQUE(world,event_id), CHECK(body->>'approval_id'=approval_id::text AND body->>'decision_id'=decision_id::text AND body->>'world'=world AND body->>'event_id'=event_id::text),`: `source_receipt_signed_sha256 text NOT NULL UNIQUE CHECK(body->>'source_receipt_signed_sha256'=source_receipt_signed_sha256),`}`}
 FOREIGN KEY(operation_id,intent_id,stage) REFERENCES ${s}.operation_receipt_v1(operation_id,intent_id,stage)
);`}).join('\n');
const locks=persona?`PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);`:'';
const sql=base+tables+`\nCREATE FUNCTION ${s}.immutable_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$ BEGIN RAISE EXCEPTION 'R37C_C_IMMUTABLE' USING ERRCODE='42501'; END $f$;
${['operation_receipt_v1',...items.map(x=>x[2])].map(t=>`ALTER TABLE ${s}.${t} ENABLE ROW LEVEL SECURITY; ALTER TABLE ${s}.${t} FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_read ON ${s}.${t} FOR SELECT TO ${o} USING(true); CREATE POLICY owner_insert ON ${s}.${t} FOR INSERT TO ${o} WITH CHECK(true);
CREATE TRIGGER immutable_row BEFORE UPDATE OR DELETE ON ${s}.${t} FOR EACH ROW EXECUTE FUNCTION ${s}.immutable_v1(); CREATE TRIGGER immutable_truncate BEFORE TRUNCATE ON ${s}.${t} FOR EACH STATEMENT EXECUTE FUNCTION ${s}.immutable_v1();`).join('\n')}
CREATE FUNCTION ${s}.receipt_guard_v1() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE c jsonb:=NEW.command; b jsonb:=c->'proof'->'operation'->'body'; n bigint:=floor(extract(epoch FROM clock_timestamp()))::bigint; BEGIN
 IF current_user<>'${o}' OR current_setting('transaction_isolation')<>'read committed' OR (b->>'expires_at') IS NULL OR n>=(b->>'expires_at')::bigint OR NEW.writer_xid IS DISTINCT FROM pg_current_xact_id() OR NEW.operation_id IS DISTINCT FROM (b->>'operation_id')::uuid OR NEW.intent_id IS DISTINCT FROM (b->>'intent_id')::uuid OR NEW.stage IS DISTINCT FROM b->>'stage' OR NEW.operation_sha256 IS DISTINCT FROM c->'proof'->'operation'->>'signed_sha256' OR NEW.manifest_sha256 IS DISTINCT FROM c->>'manifest_sha256' THEN RAISE EXCEPTION 'R37C_C_RECEIPT_DENIED'; END IF;
 ${persona?`PERFORM persona_r37c_control.require_pin_v1(b->>'deployment',NEW.manifest_sha256);`:''}
 IF EXISTS(SELECT 1 FROM ${s}.operation_receipt_v1 x WHERE x.operation_id<>NEW.operation_id AND (x.operation_id=NEW.grant_id OR x.grant_id=NEW.operation_id)) THEN RAISE EXCEPTION 'R37C_C_AUTHORITY_REUSE'; END IF;
 CASE NEW.stage ${items.map(([st,k,t])=>`WHEN '${st}' THEN IF NOT EXISTS(SELECT 1 FROM ${s}.${t} x WHERE x.operation_id=NEW.operation_id AND x.intent_id=NEW.intent_id) THEN RAISE EXCEPTION 'R37C_C_ORPHAN_RECEIPT'; END IF;`).join('\n')} ELSE RAISE EXCEPTION 'R37C_C_STAGE_DENIED'; END CASE;
 RETURN NULL;
END $f$;
CREATE CONSTRAINT TRIGGER receipt_guard AFTER INSERT ON ${s}.operation_receipt_v1 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ${s}.receipt_guard_v1();
CREATE FUNCTION ${s}.record_stage_v1(c jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE p jsonb; t jsonb; b jsonb; g jsonb; prior jsonb; oldrow jsonb; oldatt jsonb; att jsonb; rowval jsonb; rowhash text; st text; kind text; opkind text; prior_kind text; id uuid; op uuid; gid uuid; gs text; n bigint; a jsonb; initial_proof jsonb; local_i jsonb; local_s text; BEGIN
 IF current_user<>'${o}' OR current_setting('transaction_isolation')<>'read committed' OR octet_length(c::text)>33554432 OR ${s}.exact_keys_v1(c,${arr(['manifest_sha256','proof','prior','attestation','initial_history'])}) IS DISTINCT FROM true THEN RAISE EXCEPTION 'R37C_C_OWNER_ONLY'; END IF;
 ${locks}
 p:=c->'proof'; t:=p->'target'; st:=p->>'stage'; kind:=p->>'record_kind'; prior:=c->'prior'; att:=c->'attestation';
 IF p->>'owner' IS DISTINCT FROM '${os}' OR ${s}.exact_keys_v1(t,${arr(target)}) IS DISTINCT FROM true OR coalesce(c->>'manifest_sha256','') !~ '^[0-9a-f]{64}$' OR NOT coalesce(st IN (${items.map(x=>`'${x[0]}'`).join(',')}),false) OR kind IS DISTINCT FROM (CASE st ${items.map(([st,k])=>`WHEN '${st}' THEN '${k}'`).join(' ')} END) OR EXISTS(SELECT 1 FROM unnest(${arr(['terminal','clearance','dispatch_resume','day_close','execution_authorized'])}) q WHERE p->q IS DISTINCT FROM 'false'::jsonb) THEN RAISE EXCEPTION 'R37C_C_STAGE_DENIED'; END IF;
 opkind:=CASE p->>'mode' WHEN 'normal' THEN 'normal' WHEN 'recovery' THEN 'execute' ELSE NULL END;
 b:=${s}.proof_body_v1(p->'operation',opkind); n:=floor(extract(epoch FROM clock_timestamp()))::bigint; id:=(t->>'intent_id')::uuid; op:=(b->>'operation_id')::uuid;
 IF ${s}.pick_v1(b,${arr(target)}) IS DISTINCT FROM t OR st IS DISTINCT FROM t->>'stage' OR p->>'expires_at' IS DISTINCT FROM b->>'expires_at' OR n<(b->>'issued_at')::bigint OR n>=(b->>'expires_at')::bigint OR (b->>'expires_at')::bigint-(b->>'issued_at')::bigint NOT BETWEEN 1 AND 120 OR id IS NULL OR op IS NULL THEN RAISE EXCEPTION 'R37C_C_OPERATION_DENIED'; END IF;
 IF opkind='execute' THEN
  g:=${s}.proof_body_v1(p->'recovery_grant','grant'); gid:=(g->>'grant_id')::uuid; gs:=p->'recovery_grant'->>'signed_sha256';
  IF st='consume_intent' OR ${s}.pick_v1(g,${arr(target)}) IS DISTINCT FROM t OR b->>'grant_id' IS DISTINCT FROM gid::text OR b->>'grant_signed_sha256' IS DISTINCT FROM gs OR (b->>'expires_at')::bigint>(g->>'expires_at')::bigint OR (b->>'issued_at')::bigint<(g->>'issued_at')::bigint THEN RAISE EXCEPTION 'R37C_C_GRANT_DENIED'; END IF;
 ELSE IF p->'recovery_grant' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'R37C_C_GRANT_DENIED'; END IF; END IF;
 ${persona?`PERFORM persona_r37c_control.require_pin_v1(t->>'deployment',c->>'manifest_sha256');
 a:=persona_applied_delivery_admin.c_read_sealed_approval_v1((t->>'approval_id')::uuid);
 IF ${s}.pick_v1(a->'approval_body',${arr(common.filter(k=>!['intent_id','approval_signed_sha256'].includes(k)))}) IS DISTINCT FROM ${s}.pick_v1(t,${arr(common.filter(k=>!['intent_id','approval_signed_sha256'].includes(k)))}) OR a->'storedApproval'->>'signed_sha256' IS DISTINCT FROM t->>'approval_signed_sha256' OR a->>'approval_recorded_at' IS DISTINCT FROM p->>'approval_recorded_at' OR (opkind='normal' AND (n>=(a->'approval_body'->>'expires_at')::bigint OR (b->>'expires_at')::bigint>(a->'approval_body'->>'expires_at')::bigint)) THEN RAISE EXCEPTION 'R37C_C_APPROVAL_LINK_DENIED'; END IF;`:''}
 IF st='consume_intent' THEN
  IF prior IS DISTINCT FROM 'null'::jsonb OR t->'prior_row_sha256' IS DISTINCT FROM 'null'::jsonb OR t->'prior_signed_sha256' IS DISTINCT FROM 'null'::jsonb OR p->'initial_consumption' IS DISTINCT FROM 'null'::jsonb OR jsonb_typeof(c->'initial_history') IS DISTINCT FROM 'object' THEN RAISE EXCEPTION 'R37C_C_INITIAL_DENIED'; END IF;
 ELSE
  initial_proof:=${s}.proof_body_v1(p->'initial_consumption','normal');
  IF initial_proof->>'stage' IS DISTINCT FROM 'consume_intent' OR ${s}.pick_v1(initial_proof,${arr(common)}) IS DISTINCT FROM ${s}.pick_v1(t,${arr(common)}) OR initial_proof->>'operation_id'=op::text OR initial_proof->>'operation_id'=gid::text OR c->'initial_history' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'R37C_C_INITIAL_LINK_DENIED'; END IF;
  prior_kind:=CASE st WHEN 'attest_intent' THEN 'intent' WHEN 'write_source_receipt' THEN 'intent' WHEN 'attest_source_receipt' THEN 'source' WHEN 'write_completion' THEN 'source' WHEN 'attest_completion' THEN 'completion' END;
  oldrow:=prior->'row'; oldatt:=prior->'attestation';
  IF prior->>'kind' IS DISTINCT FROM prior_kind OR prior->>'row_sha256' IS DISTINCT FROM ${s}.row_digest_v1(prior_kind,oldrow) OR prior->>'row_sha256' IS DISTINCT FROM t->>'prior_row_sha256' OR ${s}.pick_v1(oldrow,${arr(common)}) IS DISTINCT FROM ${s}.pick_v1(t,${arr(common)}) OR n<(oldrow->>'recorded_at')::bigint THEN RAISE EXCEPTION 'R37C_C_PREDECESSOR_DENIED'; END IF;
  IF st LIKE 'attest_%' THEN
   IF oldatt IS DISTINCT FROM 'null'::jsonb OR t->'prior_signed_sha256' IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'R37C_C_PREDECESSOR_DENIED'; END IF;
   rowval:=${s}.proof_body_v1(att,kind); IF (rowval-'version'-'signing_key_sha256') IS DISTINCT FROM oldrow THEN RAISE EXCEPTION 'R37C_C_ATTEST_ROW_DENIED'; END IF;
   CASE st ${items.filter(x=>x[0].startsWith('attest')).map(([st,k])=>`WHEN '${st}' THEN IF NOT EXISTS(SELECT 1 FROM ${s}.${rowTable(k)} x JOIN ${s}.operation_receipt_v1 y ON y.operation_id=x.operation_id WHERE x.intent_id=id AND x.body=oldrow AND x.row_sha256=t->>'prior_row_sha256' AND y.writer_xid<>pg_current_xact_id()) THEN RAISE EXCEPTION 'R37C_C_LOCAL_ROW_DENIED'; END IF;`).join('\n')} ELSE RAISE EXCEPTION 'R37C_C_STAGE_DENIED'; END CASE;
  ELSE
   rowval:=${s}.proof_body_v1(oldatt,prior_kind); IF (rowval-'version'-'signing_key_sha256') IS DISTINCT FROM oldrow OR oldatt->>'signed_sha256' IS DISTINCT FROM t->>'prior_signed_sha256' THEN RAISE EXCEPTION 'R37C_C_SIGNED_PREDECESSOR_DENIED'; END IF;
  END IF;
  ${persona?`SELECT x.body, rr.command->'proof'->'operation' INTO STRICT local_i,a FROM ${s}.consumption_intent_v1 x JOIN ${s}.operation_receipt_v1 rr ON rr.operation_id=x.operation_id WHERE x.intent_id=id AND rr.writer_xid<>pg_current_xact_id();
  IF a IS DISTINCT FROM p->'initial_consumption' OR ${s}.pick_v1(local_i,${arr(common)}) IS DISTINCT FROM ${s}.pick_v1(t,${arr(common)}) THEN RAISE EXCEPTION 'R37C_C_LOCAL_INTENT_DENIED'; END IF;
  IF st='write_completion' THEN SELECT x.signed_sha256 INTO STRICT local_s FROM ${s}.intent_attestation_v1 x JOIN ${s}.operation_receipt_v1 y ON y.operation_id=x.operation_id WHERE x.intent_id=id AND y.writer_xid<>pg_current_xact_id(); IF oldrow->>'intent_signed_sha256' IS DISTINCT FROM local_s THEN RAISE EXCEPTION 'R37C_C_COMPLETION_LINK_DENIED'; END IF; END IF;`:`IF st='attest_source_receipt' THEN SELECT y.command->'proof'->'initial_consumption' INTO STRICT a FROM ${s}.source_receipt_v1 x JOIN ${s}.operation_receipt_v1 y ON y.operation_id=x.operation_id WHERE x.intent_id=id AND y.writer_xid<>pg_current_xact_id(); IF a IS DISTINCT FROM p->'initial_consumption' THEN RAISE EXCEPTION 'R37C_C_LOCAL_INITIAL_DENIED'; END IF; END IF;`}
 END IF;
 IF st NOT LIKE 'attest_%' THEN
  IF att IS DISTINCT FROM 'null'::jsonb THEN RAISE EXCEPTION 'R37C_C_ATTEST_UNEXPECTED'; END IF;
  rowval:=${s}.pick_v1(t,${arr(common)})||jsonb_build_object('recorded_at',n);
  IF st='write_source_receipt' THEN rowval:=rowval||jsonb_build_object('intent_signed_sha256',oldatt->>'signed_sha256'); END IF;
  IF st='write_completion' THEN rowval:=rowval||jsonb_build_object('intent_signed_sha256',oldrow->>'intent_signed_sha256','source_receipt_signed_sha256',oldatt->>'signed_sha256'); END IF;
  rowhash:=${s}.row_digest_v1(kind,rowval);
 END IF;
 -- Fixed local replay boundary. Lock per owner table to serialize cross-column ID collision checks.
 LOCK TABLE ${s}.operation_receipt_v1 IN SHARE ROW EXCLUSIVE MODE;
 IF EXISTS(SELECT 1 FROM ${s}.operation_receipt_v1 x WHERE x.operation_id IN(op,gid) OR x.grant_id IN(op,gid)) THEN RAISE EXCEPTION 'R37C_C_AUTHORITY_REUSE'; END IF;
 INSERT INTO ${s}.operation_receipt_v1(operation_id,intent_id,stage,operation_sha256,grant_id,grant_sha256,manifest_sha256,command,recorded_at) VALUES(op,id,st,p->'operation'->>'signed_sha256',gid,gs,c->>'manifest_sha256',c,n);
 CASE st
 ${items.map(([st,k,t])=>{const att=st.startsWith('attest'),first=st==='consume_intent'||st==='write_source_receipt';return `WHEN '${st}' THEN INSERT INTO ${s}.${t}(intent_id,operation_id,body,${att?'canonical_bytes,signature_bytes,signed_sha256':`row_sha256,${first?'approval_id,decision_id,world,event_id':'source_receipt_signed_sha256'}`}) VALUES(id,op,rowval,${att?`decode(att->>'canonical_bytes_hex','hex'),decode(att->>'signature_hex','hex'),att->>'signed_sha256'`:`rowhash,${first?`(t->>'approval_id')::uuid,(t->>'decision_id')::uuid,t->>'world',(t->>'event_id')::uuid`:`rowval->>'source_receipt_signed_sha256'`}`});`}).join('\n')}
 ELSE RAISE EXCEPTION 'R37C_C_STAGE_DENIED'; END CASE;
 RETURN jsonb_build_object('stage',st,'intent_id',id,'operation_id',op,'recorded_at',n,'commit_confirmed',false);
END $f$;
CREATE FUNCTION ${s}.read_slot_v1(k text,dep text,id uuid,w text,e uuid,wire text) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$
DECLARE r jsonb; a jsonb; sig bytea; rx xid8; ax xid8; sel jsonb:=jsonb_build_object('deployment',dep,'intent_id',id,'world',w,'event_id',e,'wire_sha256',wire); BEGIN
 IF current_user<>'${o}' OR current_setting('transaction_isolation')<>'read committed' OR id IS NULL OR dep IS NULL OR w IS NULL OR e IS NULL OR wire IS NULL THEN RAISE EXCEPTION 'R37C_C_READ_DENIED'; END IF;
 ${locks}
 ${persona?`IF EXISTS(SELECT 1 FROM ${s}.consumption_intent_v1 x WHERE x.world=w AND x.event_id=e AND x.intent_id<>id) THEN RAISE EXCEPTION 'R37C_C_SELECTOR_CONFLICT'; END IF;`:`IF EXISTS(SELECT 1 FROM ${s}.source_receipt_v1 x WHERE x.world=w AND x.event_id=e AND x.intent_id<>id) THEN RAISE EXCEPTION 'R37C_C_SELECTOR_CONFLICT'; END IF;`}
 CASE k ${kinds.map(k=>`WHEN '${k}' THEN SELECT x.body,y.writer_xid INTO r,rx FROM ${s}.${rowTable(k)} x JOIN ${s}.operation_receipt_v1 y ON y.operation_id=x.operation_id WHERE x.intent_id=id; SELECT x.body,x.signature_bytes,y.writer_xid INTO a,sig,ax FROM ${s}.${attTable(k)} x JOIN ${s}.operation_receipt_v1 y ON y.operation_id=x.operation_id WHERE x.intent_id=id;`).join('\n')} ELSE RAISE EXCEPTION 'R37C_C_READ_KIND_DENIED'; END CASE;
 IF r IS NULL AND a IS NOT NULL OR r IS NOT NULL AND ${s}.pick_v1(r,${arr(['deployment','intent_id','world','event_id','wire_sha256'])}) IS DISTINCT FROM sel THEN RAISE EXCEPTION 'R37C_C_SELECTOR_DENIED'; END IF;
 IF rx=pg_current_xact_id() OR ax=pg_current_xact_id() THEN RETURN jsonb_build_object('selector',sel,'state','unknown','row',NULL,'envelope',NULL); END IF;
 RETURN jsonb_build_object('selector',sel,'state',CASE WHEN r IS NULL THEN 'absent' WHEN a IS NULL THEN 'committed_unsigned' ELSE 'committed_signed' END,'row',r,'envelope',CASE WHEN a IS NULL THEN NULL ELSE jsonb_build_object('body',a,'signature',rtrim(translate(replace(encode(sig,'base64'),E'\\n',''),'+/','-_'),'=')) END);
END $f$;
${persona?`CREATE FUNCTION ${s}.read_initial_history_v1(id uuid) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY INVOKER SET search_path=pg_catalog AS $f$ DECLARE h jsonb; BEGIN
 IF current_user<>'${o}' OR current_setting('transaction_isolation')<>'read committed' OR id IS NULL THEN RAISE EXCEPTION 'R37C_C_READ_DENIED'; END IF;
 ${locks}
 SELECT command->'initial_history' INTO STRICT h FROM ${s}.operation_receipt_v1 WHERE intent_id=id AND stage='consume_intent' AND writer_xid<>pg_current_xact_id(); RETURN h;
END $f$;`:''}
REVOKE ALL ON ALL TABLES IN SCHEMA ${s} FROM PUBLIC;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA ${s} FROM PUBLIC;
RESET ROLE;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE member='${o}'::regrole OR roleid='${o}'::regrole) OR EXISTS(SELECT 1 FROM pg_class c CROSS JOIN LATERAL aclexplode(coalesce(c.relacl,acldefault('r',c.relowner))) a WHERE c.relnamespace='${s}'::regnamespace AND c.relkind='r' AND (a.grantee<>c.relowner OR c.relowner<>'${o}'::regrole OR NOT c.relrowsecurity OR NOT c.relforcerowsecurity)) OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.pronamespace='${s}'::regnamespace AND (p.proowner<>'${o}'::regrole OR a.grantee<>p.proowner OR p.prosecdef)) THEN RAISE EXCEPTION 'R37C_C_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
`;
return sql;}
for(const os of ['persona','civilization'])fs.writeFileSync(`${os}-storage.sql`,ddl(os));
