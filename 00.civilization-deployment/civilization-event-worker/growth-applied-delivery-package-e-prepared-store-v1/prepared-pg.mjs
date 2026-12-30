// Fixed role PostgreSQL 17 transport. Caller is trusted owner composition, never HTTP input.
import {types,isDeepStrictEqual} from 'node:util';
import {unpack,planValue} from './prepared-store.mjs';
import {uuid,digest} from '../growth-applied-delivery-package-e-stage-http-v2/wire.mjs';
const need=x=>{if(!x)throw Error('R37E_PREPARED_PG_HOLD')};
function exact(x,ks){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})));}
const membership="SELECT (l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND (SELECT count(*) FROM pg_auth_members x WHERE x.member=l.oid)=1 AND EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles e ON e.oid=m.roleid WHERE m.member=l.oid AND e.rolname=$1 AND NOT m.admin_option AND NOT m.inherit_option AND m.set_option AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid))) AS value FROM pg_roles l WHERE l.rolname=session_user";
const cfgKeys=['host','port','database','user','password','ca'];
const scopeKeys=['binding_id','civilization_id','persona_user_id','appointment_id','operation_key_sha256','civilization_session_id','persona_session_id','role'];
function args(x,ks){const v=exact(x,ks);need(uuid(v.id)&&typeof v.deployment==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(v.deployment));return v;}
function write(x,plan){const v=args(x,['id','deployment','kind',...(plan?['expires_at']:[]),'raw','sha256']);need(['normal','grant','execute'].includes(v.kind));const data=unpack({raw:v.raw,sha256:v.sha256});if(plan){const p=planValue(data,Math.floor(Date.now()/1000));need(p.kind===v.kind&&p.body.deployment===v.deployment&&p.body.expires_at===v.expires_at&&(v.kind==='grant'?p.body.grant_id:p.body.operation_id)===v.id);}return v;}
function validateScope(x){const v=exact(x,scopeKeys);need(scopeKeys.filter(k=>k.endsWith('_id')&&k!=='civilization_id').every(k=>uuid(v[k]))&&typeof v.civilization_id==='string'&&v.civilization_id.length>0&&Buffer.byteLength(v.civilization_id)<=256&&digest(v.operation_key_sha256)&&['applied_delivery_consumer','applied_delivery_recovery_executor'].includes(v.role));return v;}
function makePort(cfg,Client,kind){const c=exact(cfg,cfgKeys);need(typeof Client==='function'&&typeof c.host==='string'&&/^[A-Za-z0-9.-]+$/.test(c.host)&&Number.isInteger(c.port)&&c.port>0&&c.port<=65535&&typeof c.database==='string'&&/^[A-Za-z0-9_-]+$/.test(c.database)&&typeof c.user==='string'&&/^[a-z_][a-z0-9_]*$/.test(c.user)&&typeof c.password==='string'&&c.password.length>0&&c.password.length<=16384&&(Buffer.isBuffer(c.ca)||typeof c.ca==='string')&&c.ca.length>0);const ca=Buffer.from(c.ca),role='r37e_prepared_'+kind+'_v1';
 async function tx(sql,params,isWrite){
  need(process.env.NODE_TLS_REJECT_UNAUTHORIZED!=='0'&&!Object.keys(process.env).some(k=>/^PG/i.test(k)));const db=new Client({host:c.host,port:c.port,database:c.database,user:c.user,password:c.password,ssl:{ca:Buffer.from(ca),rejectUnauthorized:true},connectionTimeoutMillis:5000,query_timeout:15000,statement_timeout:10000,idle_in_transaction_session_timeout:15000,application_name:'r37e_prepared_'+kind});
  let bad=false,active=false,commitSent=false,done=false,clean=true,value=null;db.on('error',()=>{bad=true});
  const q=async(s,a=[])=>{need(!bad);const x=await db.query(s,a);need(!bad);return x;};
  const one=async(s,a=[])=>{const x=await q(s,a);need(x.rows.length===1);return exact(x.rows[0],['value']).value;};
  const identity=async()=>{const x=await q("SELECT pg_backend_pid() AS pid,pg_current_xact_id()::text AS xid,(current_user=$1 AND current_setting('transaction_isolation')='read committed') AS ok",[role]);need(x.rows.length===1);const id=exact(x.rows[0],['pid','xid','ok']);need(id.ok===true&&Number.isInteger(id.pid)&&id.pid>0&&typeof id.xid==='string'&&/^[1-9][0-9]*$/.test(id.xid));return id;};
  try{await db.connect();need(await one('SELECT (current_database()=$1 AND session_user=$2 AND current_user=session_user AND current_setting(\'server_version_num\')::int BETWEEN 170000 AND 179999 AND EXISTS(SELECT 1 FROM pg_stat_ssl WHERE pid=pg_backend_pid() AND ssl)) AS value',[c.database,c.user])===true);need(await one(membership,[role])===true);need((await q('BEGIN ISOLATION LEVEL READ COMMITTED')).command==='BEGIN');active=true;await q('SET LOCAL ROLE '+role);await q('SET LOCAL search_path=pg_catalog');await q("SET LOCAL lock_timeout='5s'");const id=await identity();value=await one(sql,params);if(isWrite)need(typeof value==='boolean');else if(value!==null)unpack(value);need(isDeepStrictEqual(await identity(),id));if(isWrite){commitSent=true;need((await q('COMMIT')).command==='COMMIT');}else need((await q('ROLLBACK')).command==='ROLLBACK');active=false;done=true;}
  catch{done=false;}finally{if(active&&!commitSent)try{need((await q('ROLLBACK')).command==='ROLLBACK');}catch{clean=false;}try{await db.end();}catch{clean=false;}}
  need(done&&clean);return value;
 }
 const read=(n,x)=>{const v=args(x,['id','deployment']);return tx('SELECT persona_r37e_prepared.'+n+'($1::uuid,$2::text) AS value',[v.id,v.deployment],false);};
 if(kind==='writer')return Object.freeze({
  putPlan(x){const v=write(x,true);return tx('SELECT persona_r37e_prepared.put_plan_v1($1::uuid,$2::text,$3::text,$4::bigint,$5::text,$6::text) AS value',[v.id,v.deployment,v.kind,v.expires_at,v.raw,v.sha256],true);},
  putProof(x){const v=write(x,false);return tx('SELECT persona_r37e_prepared.put_proof_v1($1::uuid,$2::text,$3::text,$4::text,$5::text) AS value',[v.id,v.deployment,v.kind,v.raw,v.sha256],true);},
  readPlan:x=>read('read_plan_v1',x),readProof:x=>read('read_proof_v1',x)
 });
 return Object.freeze({readPrepared(x){const v=args(x,['id','deployment','scope']);const s=validateScope(v.scope);return tx('SELECT persona_r37e_prepared.read_prepared_v1($1::uuid,$2::text,$3::jsonb) AS value',[v.id,v.deployment,JSON.stringify(s)],false);}});
}
export function createPreparedPgWriter(config,Client){return makePort(config,Client,'writer');}
export function createPreparedPgReader(config,Client){return makePort(config,Client,'reader');}
