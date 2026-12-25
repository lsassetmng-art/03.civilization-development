import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
import {fileURLToPath} from 'node:url';
import {dirname,join} from 'node:path';
const here=dirname(fileURLToPath(import.meta.url)),read=p=>readFileSync(join(here,'..',p),'utf8');
const md5=b=>createHash('md5').update(b).digest('hex');
function body(sql,name){const i=sql.indexOf('CREATE FUNCTION '+name+'(');if(i<0)throw Error('SOURCE_MISSING '+name);const tail=sql.slice(i),m=tail.match(/ AS (\$[a-zA-Z_]*\$)([\s\S]*?)\1;/);if(!m)throw Error('BODY_MISSING '+name);return md5(m[2]);}
for(const os of ['persona','civilization']){
 const schema=os+'_r37c_delivery',owner=schema+'_owner_v1',role=os==='persona'?'r37c_c_persona_recovery_reader_v1':'r37c_c_civ_recovery_reader_v1',src=read('growth-applied-delivery-package-c-storage-v2/'+(os==='persona'?'persona':'civilization')+'-storage.sql');
 const observer=os==='persona'?'persona_r37c_management.observe_self_tls_v2':'civilization_auth.a_observe_tls_v1',observerOwner=os==='persona'?'r37c_tls_observer_v1':'r37c_a_civ_tls_observer_v1',observerSrc=read(os==='persona'?'growth-applied-delivery-key-enrollment-capability-v3/capability.sql':'growth-applied-delivery-package-a-v2/civ-auth.sql');
 const obsSchema=observer.split('.')[0];const pin=(name,args,own,def,hash)=>`EXISTS(SELECT 1 FROM pg_proc WHERE oid=to_regprocedure('${name}(${args})') AND proowner=to_regrole('${own}') AND prosecdef=${def} AND md5(prosrc)='${hash}')`;
 const pins=[pin(schema+'.record_stage_v1','jsonb',owner,false,body(src,schema+'.record_stage_v1')),pin(schema+'.receipt_guard_v1','',owner,false,body(src,schema+'.receipt_guard_v1')),pin(observer,'',observerOwner,true,body(observerSrc,observer))].join('\n AND ');
 const localStages=os==='persona'?"'consume_intent','attest_intent','write_completion','attest_completion'":"'write_source_receipt','attest_source_receipt'";
 const expected=os==='persona'?"'consume_intent','attest_intent','write_completion','attest_completion'":"'write_source_receipt','attest_source_receipt'";
 const sql=`-- R37C C recovery reader: append-only migration of narrow READ authority only.
-- No LOGIN or membership provision; no write grant, no table SELECT grant.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='5s'; SET LOCAL statement_timeout='20s';
DO $gate$ BEGIN
 IF current_user<>'postgres' OR session_user<>current_user OR current_setting('server_version_num')::int NOT BETWEEN 170000 AND 179999 OR current_setting('${os}.r37c_c_recovery_reader_install_approved',true) IS DISTINCT FROM 'yes' OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname=current_user AND rolsuper) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_INSTALL_DENIED'; END IF;
 ${os==='persona'?'PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);':''}
 IF NOT (${pins}) OR to_regrole('${role}') IS NOT NULL OR to_regprocedure('${schema}.c_recovery_receipt_v1(jsonb)') IS NOT NULL OR NOT EXISTS(SELECT 1 FROM pg_class WHERE oid=to_regclass('${schema}.operation_receipt_v1') AND relowner=to_regrole('${owner}') AND relrowsecurity AND relforcerowsecurity) OR EXISTS(SELECT 1 FROM pg_auth_members WHERE member=to_regrole('${owner}') OR roleid=to_regrole('${owner}')) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_BASELINE_DENIED'; END IF;
END $gate$;
CREATE ROLE ${role} NOLOGIN NOINHERIT NOSUPERUSER NOCREATEDB NOCREATEROLE NOREPLICATION NOBYPASSRLS;
GRANT USAGE ON SCHEMA ${obsSchema} TO ${owner};
GRANT EXECUTE ON FUNCTION ${observer}() TO ${owner};
SET LOCAL ROLE ${owner};
CREATE FUNCTION ${schema}.c_recovery_receipt_v1(s jsonb) RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $f$
DECLARE op uuid; gid uuid; iid uuid; eid uuid; oh text; gh text; st text; v record; result_state text:='unknown'; epoch bigint:=NULL; target jsonb;
BEGIN
 IF current_user<>'${owner}' OR current_setting('role',true) IS DISTINCT FROM '${role}' OR current_setting('transaction_isolation')<>'read committed' OR ${observer}() IS DISTINCT FROM true OR NOT EXISTS(SELECT 1 FROM pg_roles l JOIN pg_auth_members m ON m.member=l.oid JOIN pg_roles e ON e.oid=m.roleid WHERE l.rolname=session_user AND l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND e.rolname='${role}' AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND m.set_option AND NOT m.inherit_option AND NOT m.admin_option AND (SELECT count(*) FROM pg_auth_members WHERE member=l.oid)=1 AND NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE member=e.oid)) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_SESSION_DENIED' USING ERRCODE='42501'; END IF;
 IF NOT (${pins}) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_DRIFT'; END IF;
 IF ${schema}.exact_keys_v1(s,ARRAY['deployment','intent_id','world','event_id','wire_sha256','stage','operation_id','operation_sha256','grant_id','grant_sha256']::text[]) IS DISTINCT FROM true OR octet_length(s::text)>4096 OR EXISTS(SELECT 1 FROM jsonb_each(s) j WHERE jsonb_typeof(j.value)<>'string' AND NOT(j.key IN('grant_id','grant_sha256') AND j.value='null'::jsonb)) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_SELECTOR_DENIED'; END IF;
 op:=(s->>'operation_id')::uuid; gid:=(s->>'grant_id')::uuid; iid:=(s->>'intent_id')::uuid; eid:=(s->>'event_id')::uuid; oh:=s->>'operation_sha256'; gh:=s->>'grant_sha256'; st:=s->>'stage';
 IF s->>'deployment' !~ '^[A-Za-z0-9._:-]{1,128}$' OR s->>'world' NOT IN('business','game','governance','streaming','system') OR s->>'wire_sha256' !~ '^[0-9a-f]{64}$' OR oh !~ '^[0-9a-f]{64}$' OR st NOT IN('consume_intent','attest_intent','write_source_receipt','attest_source_receipt','write_completion','attest_completion') OR op::text IS DISTINCT FROM s->>'operation_id' OR iid::text IS DISTINCT FROM s->>'intent_id' OR eid::text IS DISTINCT FROM s->>'event_id' OR op=iid OR op=eid OR iid=eid OR '00000000-0000-0000-0000-000000000000'::uuid IN(op,iid,eid) OR (gid IS NULL)<>(gh IS NULL) OR (gid IS NOT NULL AND (gid::text IS DISTINCT FROM s->>'grant_id' OR gid IN(op,iid,eid,'00000000-0000-0000-0000-000000000000'::uuid) OR gh !~ '^[0-9a-f]{64}$' OR gh=oh OR st='consume_intent')) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_SELECTOR_DENIED'; END IF;
 ${os==='persona'?'PERFORM pg_advisory_xact_lock(12400421002::bigint); PERFORM pg_advisory_xact_lock(124004,21001);':''}
 -- A single SQL snapshot counts matches and obtains the row in one statement. A negative result is not a rollback proof.
 SELECT count(*) OVER () AS matches,x.operation_id,x.operation_sha256,x.grant_id,x.grant_sha256,x.intent_id,x.stage,x.command->'proof'->'target' AS target,x.writer_xid,x.recorded_at INTO v FROM ${schema}.operation_receipt_v1 x WHERE x.operation_id IN(op,gid) OR x.grant_id IN(op,gid) OR x.operation_sha256 IN(oh,gh) OR x.grant_sha256 IN(oh,gh) OR (x.intent_id=iid AND x.stage=st) ORDER BY x.operation_id LIMIT 1;
 IF NOT FOUND THEN result_state:='absent';
 ELSIF v.matches<>1 THEN result_state:='conflict';
 ELSE
  target:=v.target;
  IF st NOT IN(${expected}) OR v.operation_id IS DISTINCT FROM op OR v.operation_sha256 IS DISTINCT FROM oh OR v.grant_id IS DISTINCT FROM gid OR v.grant_sha256 IS DISTINCT FROM gh OR v.intent_id IS DISTINCT FROM iid OR v.stage IS DISTINCT FROM st OR ${schema}.pick_v1(target,ARRAY['deployment','intent_id','world','event_id','wire_sha256']::text[]) IS DISTINCT FROM ${schema}.pick_v1(s,ARRAY['deployment','intent_id','world','event_id','wire_sha256']::text[]) THEN result_state:='conflict';
  ELSIF v.writer_xid=pg_current_xact_id() THEN result_state:='unknown';
  ELSE result_state:='committed'; epoch:=v.recorded_at; END IF;
 END IF;
 RETURN jsonb_build_object('selector',s,'owner','${os}','state',result_state,'recorded_at',epoch);
END $f$;
REVOKE ALL ON FUNCTION ${schema}.c_recovery_receipt_v1(jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT USAGE ON SCHEMA ${schema} TO ${role};
GRANT EXECUTE ON FUNCTION ${schema}.c_recovery_receipt_v1(jsonb) TO ${role};
RESET ROLE;
DO $acl$ BEGIN
 IF EXISTS(SELECT 1 FROM pg_auth_members WHERE member='${role}'::regrole OR roleid='${role}'::regrole) OR EXISTS(SELECT 1 FROM pg_class c WHERE c.relnamespace='${schema}'::regnamespace AND c.relkind='r' AND (has_table_privilege('${role}',c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege('${role}',c.oid,'SELECT,INSERT,UPDATE,REFERENCES'))) OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.pronamespace='${schema}'::regnamespace AND p.proname<>'c_recovery_receipt_v1' AND has_function_privilege('${role}',p.oid,'EXECUTE')) OR NOT has_function_privilege('${role}','${schema}.c_recovery_receipt_v1(jsonb)','EXECUTE') OR EXISTS(SELECT 1 FROM pg_proc p CROSS JOIN LATERAL aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a WHERE p.oid='${schema}.c_recovery_receipt_v1(jsonb)'::regprocedure AND (a.grantee NOT IN(p.proowner,'${role}'::regrole) OR (a.grantee<>p.proowner AND a.is_grantable))) THEN RAISE EXCEPTION 'R37C_C_RECOVERY_ACL_DENIED'; END IF;
END $acl$;
COMMIT;
`;
 writeFileSync(join(here,os+'-recovery-reader.sql'),sql);
}
