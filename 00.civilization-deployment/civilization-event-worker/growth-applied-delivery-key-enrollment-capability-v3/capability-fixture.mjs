// Disposable PG17 only. Generated signing keys, synthetic Auth and independent synthetic Civ binding.
// The fixture login has both owner SET memberships ONLY in the isolated cluster; never a runtime configuration.
import assert from 'node:assert/strict';
import {generateKeyPairSync,randomUUID,createHash,sign} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {approvalBytes,approvalSetDigest,versions as mv} from '../growth-applied-delivery-key-enrollment-authority-v1/authority.mjs';
import {manifestDigest,verifyPinnedManagementApproval} from '../growth-applied-delivery-approval-set-pin-v1/trust-pin.mjs';
import {fields,versions,signedBytes,verifyEnrollment,verifyRevocation} from '../growth-applied-delivery-key-enrollment-v1/enrollment.mjs';
import {bindManagementStorage} from '../growth-applied-delivery-key-management-storage-v2/management-port.mjs';
import {createEnrollmentCapabilityDb} from './capability-db.mjs';
import {createEnrollmentService,createRevocationService} from '../growth-applied-delivery-key-enrollment-tx-v1/enrollment-service-v2.mjs';
const pair=()=>generateKeyPairSync('ed25519'),sha=x=>createHash('sha256').update(x).digest('hex'),pub=k=>k.publicKey.export({format:'der',type:'spki'}).toString('base64'),fp=k=>sha(Buffer.from(pub(k),'base64')),person=()=>({binding_id:randomUUID(),civilization_id:'fixture-'+randomUUID(),persona_user_id:randomUUID()}),pick=(o,ks)=>Object.fromEntries(ks.map(k=>[k,o[k]])),now=()=>Math.floor(Date.now()/1000);
const roles=['appointment_admin','applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor'];
function fixture(){const a=pair(),b=pair(),rootKey=pair(),deployment='r37c-bridge-'+randomUUID(),at=now(),approver=k=>({...person(),public_key_base64:pub(k),fingerprint:fp(k)}),policy={deployment,approval_set_id:randomUUID(),approval_set_version:1,active:true,approver_a:approver(a),approver_b:approver(b)};
 const manifest={version:'persona-r37c-approval-set-release-manifest-v1',deployment,approval_set_id:policy.approval_set_id,approval_set_version:1,approval_set_sha256:approvalSetDigest(policy),prior_manifest_sha256:null,approved_change_sha256:sha('isolated bridge fixture'),valid_from_epoch:at-10,valid_until_epoch:at+3600},pin={deployment,approval_set_id:policy.approval_set_id,approval_set_version:1,manifest_sha256:manifestDigest(manifest),enabled:true};
 const manager={...person(),civilization_session_id:randomUUID(),persona_session_id:randomUUID(),grant_id:randomUUID()},claims={sub:manager.persona_user_id,session_id:manager.persona_session_id,aal:'aal2'},actor=pick(manager,['binding_id','civilization_id','persona_user_id','civilization_session_id','persona_session_id']),root={deployment,root_version:1,root_fingerprint:fp(rootKey),public_key_base64:pub(rootKey),active:true};
 const approve=(kind,f)=>{const t=now(),body={version:mv[kind],deployment,approval_id:randomUUID(),approval_set_id:policy.approval_set_id,approval_set_version:1,approval_set_sha256:manifest.approval_set_sha256,issued_at:t-1,expires_at:t+119,...f};const raw=approvalBytes(kind,body),envelope={body,signature_a:sign(null,raw,a.privateKey).toString('base64url'),signature_b:sign(null,raw,b.privateKey).toString('base64url')};const context={expected:body,manifest,policy,pin};return {kind,envelope,context,v:verifyPinnedManagementApproval(kind,envelope,body,manifest,policy,pin,t)}};
 const init=approve('root_initialize',{root_version:1,root_fingerprint:root.root_fingerprint,public_key_base64:root.public_key_base64,purpose:'r37c_key_enrollment_authority'}),grant=approve('grant_issue',{...pick(manager,['grant_id','binding_id','civilization_id','persona_user_id']),scope:'enroll_revoke',valid_from_epoch:at-1,valid_until_epoch:at+1800});
 function operation(kind,expected){const t=now(),v=kind==='enroll'?'enrollment':'revocation',authorizationBody={version:versions[v],...expected,root_version:1,root_fingerprint:root.root_fingerprint,issued_at:t-1,expires_at:t+119},authorization={body:authorizationBody,signature:sign(null,signedBytes(v,authorizationBody),rootKey.privateKey).toString('base64url')},issue=approve('operation_issue',{operation_ref:expected.management_operation_id,kind,expected,manager,grant_evidence_sha256:grant.v.evidence_sha256,root_version:1,root_fingerprint:root.root_fingerprint,valid_from_epoch:t-1,valid_until_epoch:t+300}),input={authorization,accessToken:'synthetic-fixture-token',handoffRef:sha('fixture-handoff'),operationRef:expected.management_operation_id};return {kind,issue,input,expected,target:pick(expected,['binding_id','civilization_id','persona_user_id']),authorizationBody};}
 function enroll(role){const key=pair(),t=now(),expected={deployment,key_binding_id:randomUUID(),signing_key_id:'r37c-v4:'+randomUUID(),spki_sha256:fp(key),purpose:role==='appointment_admin'?'appointment_management':'execution_operation',role_code:role,...person(),valid_from_epoch:t-1,valid_until_epoch:t+900,enrollment_id:randomUUID(),management_operation_id:randomUUID()},o=operation('enroll',expected),proofBody={version:versions.possession,...pick(expected,fields.possession.slice(1,-2)),enrollment_id:expected.enrollment_id,enrollment_signed_sha256:sha(Buffer.concat([signedBytes('enrollment',o.authorizationBody),Buffer.from(o.input.authorization.signature,'base64url')]))};o.input.proof={body:proofBody,signature:sign(null,signedBytes('possession',proofBody),key.privateKey).toString('base64url')};o.input.publicKeyBase64=pub(key);o.verified=verifyEnrollment(o.input.authorization,o.input.proof,o.input.publicKeyBase64,expected,root,t);return o}
 function revoke(o){const expected={...pick(o.expected,fields.possession.slice(1,-2)),enrollment_evidence_sha256:o.verified.enrollment_evidence_sha256,revocation_id:randomUUID(),management_operation_id:randomUUID(),reason:'isolated fixture'};const r=operation('revoke',expected);r.verified=verifyRevocation(r.input.authorization,expected,root,now());return r}
 return {deployment,manager,actor,claims,root,pin,init,grant,enroll,revoke};}
const runtimeConfig=(conf,ca,user,password)=>({...conf,ca,user,password});
if(process.argv[2]==='--check'){const f=fixture();for(const kind of ['enroll','revoke'])assert.equal(typeof createEnrollmentCapabilityDb(kind,{deployment:f.deployment,config:runtimeConfig({host:'127.0.0.1',port:5432,database:'r37c_registry_fixture'},'fixture-ca','r37c_cap_'+kind+'_fixture','fixture-password'),Client:class{},readFencedPin:async()=>null,verifySession:async()=>null}).begin,'function');for(const role of roles){const e=f.enroll(role),r=f.revoke(e);assert.equal(e.expected.role_code,role);assert.equal(r.expected.enrollment_evidence_sha256,e.verified.enrollment_evidence_sha256);}console.log('R37C_CAP_FIXTURE_GENERATION=PASS');}
else {
 const [work,portText]=process.argv.slice(2),port=Number(portText),{default:pg}=await import('pg');assert(work&&Number.isInteger(port)&&port>0&&port<=65535);
 const db='r37c_registry_fixture',user='r37c_management_fixture_login',ca=readFileSync(work+'/db/server.crt'),password=readFileSync(work+'/management-fixture-password','utf8').trim(),conf={host:'127.0.0.1',port,database:db,user,password,ssl:{ca,rejectUnauthorized:true},connectionTimeoutMillis:5000,statement_timeout:15000,query_timeout:20000};
 const clients=new Set();async function connect(c){const x=new pg.Client(c);clients.add(x);x.on('error',()=>{});await x.connect();return x}async function end(x){await x.end();clients.delete(x)};
 async function begin(){const x=await connect(conf);const identity=await x.query("SELECT current_user AS u,session_user AS s,current_database() AS d,(SELECT ssl FROM pg_stat_ssl WHERE pid=pg_backend_pid()) AS tls");assert.deepEqual(identity.rows,[{u:user,s:user,d:db,tls:true}]);assert.equal((await x.query('BEGIN ISOLATION LEVEL READ COMMITTED')).command,'BEGIN');return x;}
 const owner={m:'persona_r37c_management_owner_v1',s:'persona_r37c_key_storage_owner_v1'};const query=(c,side)=>async(q,p=[])=>{await c.query('SET LOCAL ROLE '+owner[side]);return c.query(q,p)};
 const f=fixture(),ctx=()=>({deployment:f.deployment,manifest_sha256:f.pin.manifest_sha256,enabled:true});
 try{
 const ctrl=await connect({host:work+'/s',port,database:db,user:'postgres',ssl:false});const server=await ctrl.query("SELECT current_setting('data_directory') AS dir,current_setting('listen_addresses') AS addr,current_setting('server_version_num') AS ver");assert.deepEqual(server.rows,[{dir:work+'/db',addr:'127.0.0.1',ver:'170011'}]);
 async function apply(o){const c=await begin();try{const p=bindManagementStorage(query(c,'m'),async()=>o.context);assert.equal(await p.lockLifecycle(),true);assert.equal(await p.apply(o.kind,o.envelope),o.v.evidence_sha256);assert.equal(await p.assertReady(),true);assert.equal((await c.query('COMMIT')).command,'COMMIT')}finally{await end(c)}}
 await apply(f.init);await apply(f.grant);
 const capConfig=k=>runtimeConfig(conf,ca,'r37c_cap_'+k+'_fixture',readFileSync(work+'/cap-'+k+'-password','utf8').trim());
 const capRole=k=>'r37c_'+k+'_cap_v1';
 async function service(o,{stop=false,wrongLogin=false}={}){let stored=false;const make=o.kind==='enroll'?createEnrollmentService:createRevocationService;
  class ObservedClient extends pg.Client{async query(q,p){const phase=q==='COMMIT'?'COMMIT':q==='ROLLBACK'?'ROLLBACK':q.includes('cap_enroll_v1(')?'ENROLL':q.includes('cap_revoke_v1(')?'REVOKE':'OTHER';try{const r=await super.query(q,p);if(phase==='ENROLL'||phase==='REVOKE')stored=true;if(phase==='COMMIT'&&r.command!=='COMMIT')console.log('R37C_CAP_DB_ACK='+(/^[A-Z]+$/.test(r.command??'')?r.command:'OTHER'));return r}catch(e){console.log('R37C_CAP_DB_SQLSTATE='+phase+'|'+(/^[0-9A-Z]{5}$/.test(e?.code??'')?e.code:'UNKNOWN'));throw e}}}
  const personaDb=createEnrollmentCapabilityDb(o.kind,{deployment:f.deployment,config:wrongLogin?runtimeConfig(conf,ca,conf.user,conf.password):capConfig(o.kind),Client:ObservedClient,readFencedPin:async()=>({...ctx(),enabled:!(stop&&stored)}),verifySession:async(claims,identity)=>{assert.deepEqual(claims,f.claims);return {persona_user_id:f.manager.persona_user_id,...identity}}});
  return make({deployment:f.deployment,authVerifier:{verifyAccessToken:async token=>{assert.equal(token,'synthetic-fixture-token');return f.claims}},personaDb,civilizationDb:{begin:async()=>({actor:async ref=>{assert.equal(ref,sha('fixture-handoff'));return f.actor},target:async()=>o.target,rollback:async()=> 'ROLLBACK',close:async()=>true})}}).run(o.input);
 }
 async function direct(k,fn){const c=await connect(capConfig(k));try{await c.query('BEGIN ISOLATION LEVEL READ COMMITTED');await c.query('SET LOCAL ROLE '+capRole(k));await fn(c);await c.query('ROLLBACK')}finally{await end(c)}}
 async function count(ref){return (await ctrl.query('SELECT count(*)::int AS n FROM persona_r37c_keys.authorization_consumption WHERE management_operation_id=$1',[ref])).rows[0].n}
 async function committed(o){await apply(o.issue);const r=await service(o);if(r.status!=='COMMITTED')console.log('R37C_CAP_UNEXPECTED_RESULT='+r.status+'|consumption_rows='+await count(o.expected.management_operation_id));assert.equal(r.status,'COMMITTED');assert.equal(r.cleanup_confirmed,true);assert.equal(r.receipt.management_operation_id,o.expected.management_operation_id);assert.equal(await count(o.expected.management_operation_id),1);const row=(await ctrl.query('SELECT w.authorization_id::text AS id,w.transaction_id::text AS xid,w.backend_pid AS pid FROM persona_r37c_keys.authorization_tx_witness w JOIN persona_r37c_keys.authorization_consumption a USING(authorization_id) WHERE a.management_operation_id=$1',[o.expected.management_operation_id])).rows;assert.equal(row.length,1);assert.equal(row[0].id,r.receipt.authorization_id);assert(/^[1-9][0-9]*$/.test(row[0].xid)&&row[0].pid>0);return r.receipt;}
 const before=(await ctrl.query('SELECT count(*)::int AS n FROM persona_r37c_keys.authorization_tx_witness')).rows[0].n;
 // Positive gate before any negative test. Verify source of TLS observation and that helper is inaccessible to capabilities.
 assert.deepEqual((await ctrl.query('SELECT persona_r37c_management.observe_self_tls_v2() AS tls')).rows,[{tls:false}]);
 for(const k of ['enroll','revoke']){
  await direct(k,async c=>{assert.deepEqual((await c.query('SELECT persona_r37c_management.cap_lock_v1($1) AS ok',[k])).rows,[{ok:true}])});
  await direct(k,async c=>{await assert.rejects(c.query('SELECT persona_r37c_management.observe_self_tls_v2()'),e=>e.code==='42501')});
  const nonTls=new pg.Client({...capConfig(k),ssl:false});try{await assert.rejects(nonTls.connect(),e=>e.code==='28000')}finally{await nonTls.end().catch(()=>{})}
 }
 console.log('R37C_CAP_TLS_OBSERVER_BOUNDARY=PASS');
 // Reproduce PG17 deferred INVOKER context with exact same owner/capability boundary; no application data or role changes.
 const reproSchema='r37c_cap_deferred_fixture';
 await ctrl.query(`CREATE SCHEMA ${reproSchema} AUTHORIZATION persona_r37c_key_storage_owner_v1;
 SET ROLE persona_r37c_key_storage_owner_v1;
 CREATE TABLE ${reproSchema}.hidden(id int PRIMARY KEY);
 CREATE TABLE ${reproSchema}.evidence(id int PRIMARY KEY);
 INSERT INTO ${reproSchema}.hidden VALUES(1);
 CREATE FUNCTION ${reproSchema}.check_link() RETURNS trigger LANGUAGE plpgsql SECURITY INVOKER SET search_path=pg_catalog AS $t$ BEGIN IF NOT EXISTS(SELECT 1 FROM ${reproSchema}.hidden WHERE id=NEW.id) THEN RAISE EXCEPTION 'R37C_CAP_FIXTURE_ORPHAN' USING ERRCODE='23514'; END IF; RETURN NULL; END $t$;
 CREATE CONSTRAINT TRIGGER fixture_link AFTER INSERT ON ${reproSchema}.evidence DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION ${reproSchema}.check_link();
 CREATE FUNCTION ${reproSchema}.write_check(id int,flush boolean) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog,pg_temp AS $t$ BEGIN INSERT INTO ${reproSchema}.evidence VALUES(id); IF flush THEN SET CONSTRAINTS ${reproSchema}.fixture_link IMMEDIATE; END IF; END $t$;
 REVOKE ALL ON SCHEMA ${reproSchema} FROM PUBLIC;
 REVOKE ALL ON FUNCTION ${reproSchema}.write_check(int,boolean),${reproSchema}.check_link() FROM PUBLIC;
 GRANT USAGE ON SCHEMA ${reproSchema} TO r37c_enroll_cap_v1;
 GRANT EXECUTE ON FUNCTION ${reproSchema}.write_check(int,boolean) TO r37c_enroll_cap_v1;
 RESET ROLE;`);
 try{
  const c=await connect(capConfig('enroll'));try{
   const begin=async()=>{await c.query('BEGIN');await c.query('SET LOCAL ROLE '+capRole('enroll'))};
   await begin();await c.query('SELECT '+reproSchema+'.write_check(1,false)');await assert.rejects(c.query('COMMIT'),e=>e.code==='42501');
   assert.equal((await ctrl.query('SELECT count(*)::int AS n FROM '+reproSchema+'.evidence')).rows[0].n,0);
   await begin();await assert.rejects(c.query('SELECT * FROM '+reproSchema+'.hidden'),e=>e.code==='42501');await c.query('ROLLBACK');
   await begin();await c.query('SELECT '+reproSchema+'.write_check(1,true)');assert.equal((await c.query('COMMIT')).command,'COMMIT');
   await begin();await assert.rejects(c.query('SELECT '+reproSchema+'.write_check(2,true)'),e=>e.code==='23514');await c.query('ROLLBACK');
   assert.deepEqual((await ctrl.query('SELECT id FROM '+reproSchema+'.evidence ORDER BY id')).rows,[{id:1}]);
  }finally{await end(c)}
 }finally{await ctrl.query('DROP SCHEMA '+reproSchema+' CASCADE')}
 console.log('R37C_CAP_DEFERRED_INVOKER_REPRO=PASS');
 for(const k of ['enroll','revoke']){
  for(const sql of ['SET LOCAL ROLE persona_r37c_key_storage_owner_v1','SET LOCAL ROLE persona_r37c_management_owner_v1','SELECT * FROM persona_r37c_keys.authorization_consumption','SELECT * FROM persona_r37c_management.management_evidence','SELECT persona_r37c_keys.store_verified_revocation(NULL,NULL)','SELECT persona_r37c_management.store_verified_v1(NULL,NULL,NULL,NULL,NULL,NULL)',k==='enroll'?"SELECT persona_r37c_keys.cap_revoke_v1(NULL,NULL,NULL,NULL,NULL)":"SELECT persona_r37c_keys.cap_enroll_v1(NULL,NULL,NULL,NULL,NULL,NULL,NULL,NULL)"]){await direct(k,async c=>{await assert.rejects(c.query(sql),e=>e.code==='42501')});}
  await direct(k,async c=>{await assert.rejects(c.query('SELECT persona_r37c_management.cap_lock_v1($1)',[k==='enroll'?'revoke':'enroll']),/R37C_CAP_SESSION_DENIED/)});
 }
 console.log('R37C_CAP_ROLE_BOUNDARIES=PASS');
 const scope=f.enroll(roles[0]),other=f.enroll(roles[0]);await apply(scope.issue);await direct('enroll',async c=>{const v=other.verified;await assert.rejects(c.query('SELECT persona_r37c_keys.cap_enroll_v1($1,$2,$3,$4,$5,$6,$7,$8)',[scope.expected.management_operation_id,f.deployment,f.pin.manifest_sha256,Buffer.from(v.enrollment.canonical_bytes_hex,'hex'),Buffer.from(v.enrollment.signature_hex,'hex'),Buffer.from(v.possession.canonical_bytes_hex,'hex'),Buffer.from(v.possession.signature_hex,'hex'),other.input.publicKeyBase64]),/R37C_CAP_SCOPE_DENIED/)});assert.equal(await count(scope.expected.management_operation_id),0);console.log('R37C_CAP_SIGNED_SCOPE_DENIED=PASS');
 let historical;for(const role of roles){const e=f.enroll(role),r=await committed(e),v=f.revoke(e);await committed(v);historical={o:v,receipt:(await ctrl.query('SELECT authorization_id::text AS authorization_id,signed_sha256 FROM persona_r37c_keys.authorization_consumption WHERE management_operation_id=$1',[v.expected.management_operation_id])).rows[0]};assert.equal((await ctrl.query('SELECT is_revoked FROM personaos.signing_key_registry WHERE signing_key_id=$1',[e.expected.signing_key_id])).rows[0].is_revoked,true);}
 console.log('R37C_CAP_ALL_ROLES=PASS');
 const h=historical;await direct('revoke',async c=>{await assert.rejects(c.query('SELECT persona_r37c_keys.cap_evidence_v1($1,$2)',['revoke',h.receipt.authorization_id]),/R37C_CAP_WITNESS_DENIED/)});assert.equal((await service(h.o)).status,'REJECTED');assert.equal(await count(h.o.expected.management_operation_id),1);console.log('R37C_CAP_HISTORICAL_DENIED=PASS');
 const stopped=f.enroll(roles[0]);await apply(stopped.issue);assert.equal((await service(stopped,{stop:true})).status,'REJECTED');assert.equal(await count(stopped.expected.management_operation_id),0);assert.equal((await ctrl.query('SELECT count(*)::int AS n FROM persona_r37c_keys.authorization_tx_witness WHERE authorization_id=$1',[stopped.expected.enrollment_id])).rows[0].n,0);assert.equal((await ctrl.query('SELECT count(*)::int AS n FROM personaos.signing_key_registry WHERE signing_key_id=$1',[stopped.expected.signing_key_id])).rows[0].n,0);console.log('R37C_CAP_STOP_ROLLBACK=PASS');
 const wrong=f.enroll(roles[1]);await apply(wrong.issue);assert.equal((await service(wrong,{wrongLogin:true})).status,'REJECTED');assert.equal(await count(wrong.expected.management_operation_id),0);console.log('R37C_CAP_OWNER_LOGIN_DENIED=PASS');
 assert.equal((await ctrl.query('SELECT count(*)::int AS n FROM persona_r37c_keys.authorization_tx_witness')).rows[0].n,before+8);
 }finally{await Promise.allSettled([...clients].map(x=>x.end()))}
}
