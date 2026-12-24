// Private composition only. No production credentials or public routes.
import {types,isDeepStrictEqual} from 'node:util';
import {createPersonaAuthVerifier} from '../civilization-persona-private-binding-service-v1-pg18-compatibility/persona-auth-verifier.mjs';
import {createEnrollmentService,createRevocationService} from '../growth-applied-delivery-key-enrollment-tx-v1/enrollment-service-v2.mjs';
import {createEnrollmentCapabilityDb} from './enrollment-db.mjs';
import {verifyPinnedManagementApproval,bindCurrentApprovalSet} from '../growth-applied-delivery-approval-set-pin-v1/trust-pin.mjs';
import {approvalBytes} from '../growth-applied-delivery-key-enrollment-authority-v1/authority.mjs';
const deny=()=>Error('R37C_A_RUNTIME_DENIED');const need=x=>{if(!x)throw deny()};
const uid=x=>typeof x==='string'&&/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const dep=x=>typeof x==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(x);
const exact=(x,ks)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})))};
const claimsFields=['iss','aud','sub','session_id','role','aal','is_anonymous','iat','exp'];
const pick=(o,ks)=>Object.freeze(Object.fromEntries(ks.map(k=>[k,o[k]])));
// This adapter is request scoped. It accepts only the independently verified result; no caller-supplied claims or echo.
export function bindVerifiedProof(verifier,issuer,clock=()=>Math.floor(Date.now()/1000)){
 need(typeof verifier?.verifyAccessToken==='function'&&typeof issuer==='string'&&typeof clock==='function');let proof=null;
 const verifyAccessToken=async token=>{proof=null;const p=exact(await verifier.verifyAccessToken(token),claimsFields);const t=clock();need(p.iss===issuer&&p.aud==='authenticated'&&p.role==='authenticated'&&p.aal==='aal2'&&p.is_anonymous===false&&uid(p.sub)&&uid(p.session_id)&&Number.isSafeInteger(p.iat)&&Number.isSafeInteger(p.exp)&&p.iat>0&&p.iat<=t&&p.exp>t);proof=p;return pick(p,['sub','session_id','aal'])};
 const proofFor=small=>{need(proof&&isDeepStrictEqual(exact(small,['sub','session_id','aal']),pick(proof,['sub','session_id','aal']))&&proof.exp>clock());return proof};
 return Object.freeze({verifyAccessToken,proofFor});
}
const roles=Object.freeze({control:'r37c_a_control_writer_v1',issuer:'r37c_a_management_issuer_v1',civ:'r37c_a_civ_reader_v1'});
const membership="SELECT (l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND (SELECT count(*) FROM pg_auth_members x WHERE x.member=l.oid)=1 AND EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles e ON e.oid=m.roleid WHERE m.member=l.oid AND e.rolname=$1 AND NOT m.admin_option AND NOT m.inherit_option AND m.set_option AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid))) AS value FROM pg_roles l WHERE l.rolname=session_user";
// Not exported: the caller can never submit arbitrary SQL through a public port.
function transport(kind,config,Client){
 need(Object.hasOwn(roles,kind)&&typeof Client==='function'&&config&&typeof config.host==='string'&&/^[A-Za-z0-9.-]+$/.test(config.host)&&Number.isInteger(config.port)&&config.port>=1&&config.port<=65535&&typeof config.database==='string'&&/^[A-Za-z0-9_-]+$/.test(config.database)&&typeof config.user==='string'&&/^[a-z_][a-z0-9_]*$/.test(config.user)&&typeof config.password==='string'&&config.password.length>0&&config.password.length<=16384&&(typeof config.ca==='string'||Buffer.isBuffer(config.ca))&&config.ca.length>0);
 const role=roles[kind],cfg={host:config.host,port:config.port,database:config.database,user:config.user,password:config.password,ssl:{ca:Buffer.from(config.ca),rejectUnauthorized:true},connectionTimeoutMillis:5000,query_timeout:20000,statement_timeout:15000,idle_in_transaction_session_timeout:25000,application_name:'r37c_a_'+kind};
 return async()=>{need(process.env.NODE_TLS_REJECT_UNAUTHORIZED!=='0'&&!Object.keys(process.env).some(k=>/^PG/i.test(k)));const c=new Client({...cfg,ssl:{...cfg.ssl,ca:Buffer.from(cfg.ssl.ca)}});let active=false,closed=false,broken=false,id=null;c.on('error',()=>{broken=true});
  const q=async(sql,args=[])=>{need(!closed&&!broken);const r=await c.query(sql,args);need(!broken);return r};
  const one=async(sql,args=[])=>{const r=await q(sql,args);need(r.rows.length===1&&Object.hasOwn(r.rows[0],'value'));return r.rows[0].value};
  const finish=async cmd=>{need(active);active=false;const r=await q(cmd);need(r.command===cmd);return cmd};
  const close=async()=>{if(!closed){closed=true;await c.end()}return true};
  try{await c.connect();need(await one('SELECT (current_database()=$1 AND session_user=$2 AND current_user=session_user AND EXISTS(SELECT 1 FROM pg_stat_ssl WHERE pid=pg_backend_pid() AND ssl)) AS value',[cfg.database,cfg.user])===true);need(await one(membership,[role])===true);need((await q('BEGIN ISOLATION LEVEL READ COMMITTED')).command==='BEGIN');active=true;await q('SET LOCAL ROLE '+role);await q('SET LOCAL search_path=pg_catalog');await q("SET LOCAL lock_timeout='3s'");
   const identity=async()=>{const r=await q("SELECT pg_backend_pid() AS pid,pg_current_xact_id()::text AS xid,(current_user=$1 AND current_setting('transaction_isolation')='read committed') AS ok",[role]);need(r.rows.length===1&&r.rows[0].ok===true&&Number.isInteger(r.rows[0].pid)&&r.rows[0].pid>0&&/^[1-9][0-9]*$/.test(r.rows[0].xid));return pick(r.rows[0],['pid','xid'])};
   id=await identity();return Object.freeze({async call(sql,args=[]){need(active&&isDeepStrictEqual(await identity(),id));const v=await one(sql,args);need(v!==null&&isDeepStrictEqual(await identity(),id));return v},commit:()=>finish('COMMIT'),rollback:()=>finish('ROLLBACK'),close});
  }catch{try{if(active)await finish('ROLLBACK')}catch{}try{await close()}catch{}throw deny()}
 };
}
const status=(s,v=null,cleanup=true)=>Object.freeze({status:s,receipt:v,cleanup_confirmed:cleanup,retry_allowed:false,release:false});
async function transact(begin,action){let t,sent=false,ok=false,value=null,cleanup=true;try{t=await begin();value=await action(t);sent=true;need(await t.commit()==='COMMIT');ok=true}catch{}finally{if(t){if(!sent)try{need(await t.rollback()==='ROLLBACK')}catch{cleanup=false}try{need(await t.close()===true)}catch{cleanup=false}}}return status(ok?'COMMITTED':sent?'COMMIT_UNKNOWN':cleanup?'REJECTED':'CLEANUP_UNCONFIRMED',ok?value:null,cleanup)}
export function createControlWriter({config,Client,clock=()=>Math.floor(Date.now()/1000)}={}){
 const begin=transport('control',config,Client);
 return Object.freeze({
  activate:async({manifest,policy,pin,priorRevision,changeRef}={})=>transact(begin,async t=>{const r=bindCurrentApprovalSet(manifest,policy,pin,clock());need(uid(changeRef)&&Number.isSafeInteger(priorRevision)&&priorRevision>=0);const v=await t.call('SELECT persona_r37c_control.activate_v1($1::jsonb,$2::jsonb,$3::text,$4::bigint,$5::uuid)::text AS value',[JSON.stringify(r.manifest),JSON.stringify(r.policy),r.manifest_sha256,priorRevision,changeRef]);need(v===String(priorRevision+1));return Object.freeze({revision:v,manifest_sha256:r.manifest_sha256})}),
  stop:async({deployment,priorRevision,manifestSha256,changeRef}={})=>transact(begin,async t=>{need(dep(deployment)&&Number.isSafeInteger(priorRevision)&&priorRevision>0&&hex(manifestSha256)&&uid(changeRef));const v=await t.call('SELECT persona_r37c_control.stop_v1($1::text,$2::bigint,$3::text,$4::uuid)::text AS value',[deployment,priorRevision,manifestSha256,changeRef]);need(v===String(priorRevision+1));return Object.freeze({revision:v,enabled:false})}),
  recordIntent:async({kind,expected,priorRevision,changeRef}={})=>transact(begin,async t=>{approvalBytes(kind,expected);need(uid(changeRef)&&Number.isSafeInteger(priorRevision)&&priorRevision>0);const v=await t.call('SELECT persona_r37c_control.record_intent_v1($1::text,$2::jsonb,$3::bigint,$4::uuid)::text AS value',[kind,JSON.stringify(expected),priorRevision,changeRef]);need(v===expected.approval_id);return Object.freeze({approval_id:v})})});
}
const evidenceFields=['body','canonical_bytes_hex','signature_a_hex','signature_b_hex','manifest_sha256','evidence_sha256'];
export function createManagementIssuer({deployment,config,Client,clock=()=>Math.floor(Date.now()/1000)}={}){
 need(dep(deployment));const begin=transport('issuer',config,Client);
 return Object.freeze({issue:async(kind,envelope)=>transact(begin,async t=>{const e=exact(envelope,['body','signature_a','signature_b']);need(e.body&&typeof e.body==='object'&&!types.isProxy(e.body)&&Object.getPrototypeOf(e.body)===Object.prototype);const d=Object.getOwnPropertyDescriptor(e.body,'approval_id');need(d?.enumerable&&Object.hasOwn(d,'value'));const id=d.value;need(uid(id));const context=()=>t.call('SELECT persona_r37c_control.issuer_context_v1($1::text,$2::text,$3::uuid) AS value',[deployment,kind,id]);const verify=async()=>{const c=exact(await context(),['expected','manifest','policy','pin']);return pick(verifyPinnedManagementApproval(kind,e,c.expected,c.manifest,c.policy,c.pin,clock()),evidenceFields)};const v=await verify();need(v.body.deployment===deployment&&v.body.approval_id===id);need(await t.call('SELECT persona_r37c_management.a_issue_v1($1::text,$2::jsonb,$3::bytea,$4::bytea,$5::bytea,$6::text) AS value',[kind,JSON.stringify(v.body),Buffer.from(v.canonical_bytes_hex,'hex'),Buffer.from(v.signature_a_hex,'hex'),Buffer.from(v.signature_b_hex,'hex'),v.manifest_sha256])===v.evidence_sha256);need(isDeepStrictEqual(await verify(),v));need(isDeepStrictEqual(await t.call('SELECT persona_r37c_management.a_ready_v1($1::text,$2::text,$3::uuid) AS value',[deployment,kind,id]),v));return Object.freeze({approval_id:id,evidence_sha256:v.evidence_sha256})})});
}
export function createCivilizationReader({kind='enroll',config,Client}={}){
 need(['enroll','revoke'].includes(kind));const targetQuery=kind==='enroll'?'SELECT civilization_auth.a_target_v1($1::jsonb) AS value':'SELECT civilization_auth.a_revocation_target_v1($1::jsonb) AS value';const begin=transport('civ',config,Client);return Object.freeze({async begin(){const t=await begin();let done=false;return Object.freeze({actor:(ref,m)=>{need(!done&&hex(ref));return t.call('SELECT civilization_auth.a_actor_v1($1::text,$2::jsonb) AS value',[ref,JSON.stringify(m)])},target:m=>{need(!done);return t.call(targetQuery,[JSON.stringify(m)])},rollback:()=>{need(!done);done=true;return t.rollback()},close:t.close})}});
}
// Live provider configuration is trusted deployment input. Each request gets a new proof closure.
// No caller-selectable verifier, database, pin or role. Only the fixed service's input is accepted.
export function createEnrollmentRuntime(kind,{deployment,authConfig,personaConfig,civilizationConfig,Client,clock=()=>Math.floor(Date.now()/1000)}={}){
 need(dep(deployment)&&['enroll','revoke'].includes(kind)&&typeof clock==='function');const verifier=createPersonaAuthVerifier(authConfig),issuer=authConfig.issuer,civilizationDb=createCivilizationReader({kind,config:civilizationConfig,Client});
 return Object.freeze({async run(input){const auth=bindVerifiedProof(verifier,issuer,clock),personaDb=createEnrollmentCapabilityDb(kind,{deployment,config:personaConfig,Client,proofFor:auth.proofFor});return (kind==='enroll'?createEnrollmentService:createRevocationService)({deployment,authVerifier:{verifyAccessToken:auth.verifyAccessToken},personaDb,civilizationDb,clock}).run(input)}});
}
