// Fixed private runtime. Only trusted composition supplies credentials, manifest and signing-key pin.
import {types,isDeepStrictEqual} from 'node:util';
import {createPublicKey} from 'node:crypto';
import {createPersonaAuthVerifier} from '../civilization-persona-private-binding-service-v1-pg18-compatibility/persona-auth-verifier.mjs';
import {createV4AppointmentPrepareService,createV4AppointmentExecuteService} from '../growth-applied-delivery-execution-appointment-service-v4/appointment-service.mjs';
import {verifyAppointmentKeyBoundary} from '../growth-applied-delivery-package-b-key-boundary-v1/key-boundary.mjs';
import {prepareAppointmentStorageEvidence} from '../growth-applied-delivery-execution-appointment-storage-v4/appointment-storage.mjs';
const need=x=>{if(!x)throw Error('R37C_B_PORT_DENIED')};
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const dep=x=>typeof x==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(x);
const uuid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const now=()=>Math.floor(Date.now()/1000);
const exact=(x,ks)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})))};
const equal=(a,b)=>need(isDeepStrictEqual(a,b));
const roles=Object.freeze({prepare:'r37c_b_prepare_v1',execute:'r37c_b_execute_v1',civ:'r37c_b_civ_reader_v1'});
const memberSQL="SELECT (l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND (SELECT count(*) FROM pg_auth_members x WHERE x.member=l.oid)=1 AND EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles e ON e.oid=m.roleid WHERE m.member=l.oid AND e.rolname=$1 AND NOT m.admin_option AND NOT m.inherit_option AND m.set_option AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid))) AS value FROM pg_roles l WHERE l.rolname=session_user";
const transport=(kind,config,Client)=>{
 need(Object.hasOwn(roles,kind)&&typeof Client==='function'&&config&&typeof config.host==='string'&&/^[A-Za-z0-9.-]+$/.test(config.host)&&Number.isInteger(config.port)&&config.port>=1&&config.port<=65535&&typeof config.database==='string'&&/^[A-Za-z0-9_-]+$/.test(config.database)&&typeof config.user==='string'&&/^[a-z_][a-z0-9_]*$/.test(config.user)&&typeof config.password==='string'&&config.password.length>0&&config.password.length<=16384&&(Buffer.isBuffer(config.ca)||typeof config.ca==='string')&&config.ca.length>0);
 const role=roles[kind],cfg={host:config.host,port:config.port,database:config.database,user:config.user,password:config.password,ssl:{ca:Buffer.from(config.ca),rejectUnauthorized:true},connectionTimeoutMillis:5000,query_timeout:20000,statement_timeout:15000,idle_in_transaction_session_timeout:25000,application_name:'r37c_b_'+kind};
 return async()=>{need(process.env.NODE_TLS_REJECT_UNAUTHORIZED!=='0'&&!Object.keys(process.env).some(k=>/^PG/i.test(k)));const c=new Client({...cfg,ssl:{...cfg.ssl,ca:Buffer.from(cfg.ssl.ca)}});let active=false,closed=false,broken=false;c.on('error',()=>{broken=true});
  const q=async(sql,args=[])=>{need(!closed&&!broken);const r=await c.query(sql,args);need(!broken);return r};
  const one=async(sql,args=[])=>{const r=await q(sql,args);need(r.rows.length===1&&Object.hasOwn(r.rows[0],'value'));return r.rows[0].value};
  const finish=async cmd=>{need(active);active=false;const r=await q(cmd);need(r.command===cmd);return cmd};
  const close=async()=>{if(!closed){closed=true;await c.end()}return true};
  const identity=async()=>{const r=await q("SELECT pg_backend_pid() AS pid,pg_current_xact_id()::text AS xid,(current_user=$1 AND current_setting('transaction_isolation')='read committed') AS ok",[role]);need(r.rows.length===1&&r.rows[0].ok===true&&Number.isInteger(r.rows[0].pid)&&r.rows[0].pid>0&&/^[1-9][0-9]*$/.test(r.rows[0].xid));return {pid:r.rows[0].pid,xid:r.rows[0].xid}};
  try{await c.connect();need(await one('SELECT (current_database()=$1 AND session_user=$2 AND current_user=session_user AND EXISTS(SELECT 1 FROM pg_stat_ssl WHERE pid=pg_backend_pid() AND ssl)) AS value',[cfg.database,cfg.user])===true);need(await one(memberSQL,[role])===true);need((await q('BEGIN ISOLATION LEVEL READ COMMITTED')).command==='BEGIN');active=true;await q('SET LOCAL ROLE '+role);await q('SET LOCAL search_path=pg_catalog');await q("SET LOCAL lock_timeout='5s'");const id=await identity();
   const same=async()=>{need(active);equal(await identity(),id)};
   return Object.freeze({same,async call(sql,args=[]){await same();const v=await one(sql,args);await same();need(v!==null);return v},commit:async()=>{await same();return finish('COMMIT')},rollback:()=>finish('ROLLBACK'),close});
  }catch{try{if(active)await finish('ROLLBACK')}catch{}try{await close()}catch{}throw Error('R37C_B_PORT_DENIED')}
 };
};
const proofFields=['iss','aud','sub','session_id','role','aal','is_anonymous','iat','exp'];
function proof(c,b){const x=exact(c,proofFields);need(x.aud==='authenticated'&&x.role==='authenticated'&&x.aal==='aal2'&&x.is_anonymous===false&&x.sub===b.actor_persona_user_id&&x.session_id===b.actor_persona_session_id&&uuid(x.sub)&&uuid(x.session_id)&&typeof x.iss==='string'&&Number.isSafeInteger(x.iat)&&Number.isSafeInteger(x.exp)&&x.iat>0&&x.iat<=now()&&x.exp>now());return x;}
const queries=Object.freeze(Object.fromEntries(['check','prepare','record','read_approval','read_record'].map(n=>[n,`SELECT persona_admin.b_${n}_v1($1::jsonb,$2::jsonb,$3::bytea,$4::bytea,$5::jsonb,$6::text) AS value`])));
export function createAppointmentPersonaPort(mode,{deployment,manifestSha256,managementPublicKey,config,Client}={}){
 need(['prepare','execute'].includes(mode)&&dep(deployment)&&hex(manifestSha256)&&managementPublicKey?.type==='public'&&managementPublicKey.asymmetricKeyType==='ed25519');
 const key=createPublicKey({key:managementPublicKey.export({format:'der',type:'spki'}),format:'der',type:'spki'}),trusted={deployment,publicKey:key},begin=transport(mode,config,Client);
 return Object.freeze({async begin(){const t=await begin();let v=null,claims=null,keys=null,written=false,final=false;
  const args=()=>{need(v&&claims&&keys);return [JSON.stringify(v.event),JSON.stringify(v.envelope),Buffer.from(v.canonical_bytes_hex,'hex'),Buffer.from(v.signature_hex,'hex'),JSON.stringify(claims),manifestSha256]};
  const check=async(w,c)=>{const fresh=prepareAppointmentStorageEvidence(w.envelope,trusted,now());equal(w,fresh);if(v)equal(v,fresh);const nextClaims=proof(c,fresh.envelope.body);const result=exact(await t.call(queries.check,[JSON.stringify(fresh.event),JSON.stringify(fresh.envelope),Buffer.from(fresh.canonical_bytes_hex,'hex'),Buffer.from(fresh.signature_hex,'hex'),JSON.stringify(nextClaims),manifestSha256]),['authorizing_event_id','keys']);need(result.authorizing_event_id===fresh.event.authorizing_event_id);const nextKeys=verifyAppointmentKeyBoundary(fresh.envelope.body,result.keys,{deployment,managementPublicKey:key},now());if(keys)equal(keys,nextKeys);v=fresh;claims=nextClaims;keys=nextKeys;final=written;return result.authorizing_event_id};
  const write=async(w,c)=>{need(!written&&v&&keys);equal(v,w);equal(claims,proof(c,v.envelope.body));const r=await t.call(queries[mode==='prepare'?'prepare':'record'],args());need(r===v.event[mode==='prepare'?'approval_ref':'event_id']);written=true;final=false;return r};
  const port={check,async checkKeys(b){need(v&&keys);equal(b,v.envelope.body);await t.same();return keys},async readApproval(id){need(v&&id===v.event.approval_ref);return t.call(queries.read_approval,args())},async commit(){need(written&&final);return t.commit()},rollback:t.rollback,close:t.close};
  if(mode==='prepare')port.prepare=write;else{port.record=write;port.readRecord=async id=>{need(written&&id===v.event.event_id);return t.call(queries.read_record,args())}}return Object.freeze(port);
 }});
}
export function createAppointmentCivilizationPort({config,Client}={}){
 const begin=transport('civ',config,Client);return Object.freeze({async begin(){const t=await begin();let body=null;return Object.freeze({async actor(ref,b){need(hex(ref)&&uuid(b.actor_binding_id));if(body)equal(b,body);const a={binding_id:b.actor_binding_id,civilization_id:b.actor_civilization_id,persona_user_id:b.actor_persona_user_id,civilization_session_id:b.actor_civilization_session_id,persona_session_id:b.actor_persona_session_id};equal(await t.call('SELECT civilization_auth.b_actor_v1($1::text,$2::jsonb) AS value',[ref,JSON.stringify(a)]),a);body=b;return a.binding_id},async target(b){need(body&&['appoint','revoke'].includes(b.event_kind));equal(b,body);const a={binding_id:b.subject_binding_id,civilization_id:b.subject_civilization_id,persona_user_id:b.subject_persona_user_id};const sql=b.event_kind==='appoint'?'SELECT civilization_auth.b_target_v1($1::jsonb) AS value':'SELECT civilization_auth.b_revocation_target_v1($1::jsonb) AS value';equal(await t.call(sql,[JSON.stringify(a)]),a);return a.binding_id},rollback:t.rollback,close:t.close})}});
}
// No HTTP endpoint, runtime credentials, real Auth session or pin provisioned here.
export function createAppointmentRuntime(mode,{deployment,manifestSha256,managementPublicKey,authConfig,personaConfig,civilizationConfig,Client}={}){
 const personaDb=createAppointmentPersonaPort(mode,{deployment,manifestSha256,managementPublicKey,config:personaConfig,Client});const civilizationDb=createAppointmentCivilizationPort({config:civilizationConfig,Client});const authVerifier=createPersonaAuthVerifier(authConfig);
 return (mode==='prepare'?createV4AppointmentPrepareService:createV4AppointmentExecuteService)({config:{deployment,publicKey:managementPublicKey},authVerifier,personaDb,civilizationDb});
}
