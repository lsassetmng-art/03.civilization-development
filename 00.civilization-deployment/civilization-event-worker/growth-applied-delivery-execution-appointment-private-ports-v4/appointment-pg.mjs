// Trusted composition only. Fixed V4 SQL/TLS ports. No Auth or registry implementation.
const roles=Object.freeze({'persona-prepare':'r37c_v4_appointment_prepare','persona-execute':'r37c_v4_appointment_execute','civilization-prepare':'r37c_v4_civ_prepare','civilization-execute':'r37c_v4_civ_execute'});
const deny=()=>Error('R37C_V4_PRIVATE_PORT_DENIED');
const need=x=>{if(!x)throw deny()};
const text=(x,n)=>typeof x==='string'&&Buffer.byteLength(x)>0&&Buffer.byteLength(x)<=n;
const uuid=x=>{need(typeof x==='string'&&/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000');return x};
const digest=x=>{need(typeof x==='string'&&/^[0-9a-f]{64}$/.test(x));return x};
const bytes=(x,n,exact=false)=>{need(typeof x==='string'&&x.length>0&&x.length%2===0&&x.length<=n*2&&(!exact||x.length===n*2)&&/^[0-9a-f]+$/.test(x));return Buffer.from(x,'hex')};
const json=(x,n)=>{need(x!==null&&typeof x==='object'&&!Array.isArray(x));const s=JSON.stringify(x);need(text(s,n));return s};
const args=(v,c)=>[json(v.event,8192),json(v.envelope,16384),bytes(v.canonical_bytes_hex,8192),bytes(v.signature_hex,64,true),json(c,4096)];
const pcall=n=>`SELECT persona_admin.private_v4_appointment_${n}($1::jsonb,$2::jsonb,$3::bytea,$4::bytea,$5::jsonb) AS value`;
const identity='SELECT (current_database()=$1 AND session_user=$2 AND current_user=session_user AND EXISTS(SELECT 1 FROM pg_stat_ssl WHERE pid=pg_backend_pid() AND ssl)) AS value';
const membership="SELECT (NOT r.rolsuper AND NOT r.rolcreaterole AND NOT r.rolcreatedb AND NOT r.rolreplication AND NOT r.rolbypassrls AND NOT r.rolinherit AND r.rolcanlogin AND (SELECT count(*) FROM pg_auth_members m WHERE m.member=r.oid)=1 AND EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles e ON e.oid=m.roleid WHERE m.member=r.oid AND e.rolname=$1 AND NOT m.admin_option AND NOT m.inherit_option AND m.set_option AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid))) AS value FROM pg_roles r WHERE r.rolname=session_user";
export function createV4AppointmentPgPort(kind,cfg,Client,keyRegistry){
 need(Object.hasOwn(roles,kind)&&typeof Client==='function'&&cfg&&typeof cfg.host==='string'&&/^[A-Za-z0-9.-]+$/.test(cfg.host)&&Number.isInteger(cfg.port)&&cfg.port>=1&&cfg.port<=65535&&typeof cfg.database==='string'&&/^[A-Za-z0-9_-]+$/.test(cfg.database)&&typeof cfg.user==='string'&&/^[a-z_][a-z0-9_]*$/.test(cfg.user)&&text(cfg.password,16384)&&(Buffer.isBuffer(cfg.ca)||typeof cfg.ca==='string')&&cfg.ca.length>0);
 const role=roles[kind],persona=kind.startsWith('persona-'),prepare=kind.endsWith('-prepare');
 // No default registry, no echo of expected key identities. A trusted registry must be wired before Persona port creation.
 need(persona?typeof keyRegistry?.readAppointmentKeys==='function':keyRegistry===undefined);
 const readKeys=persona?keyRegistry.readAppointmentKeys.bind(keyRegistry):null;
 const config={host:cfg.host,port:cfg.port,database:cfg.database,user:cfg.user,password:cfg.password,ssl:{ca:Buffer.from(cfg.ca),rejectUnauthorized:true},connectionTimeoutMillis:5000,query_timeout:8000,statement_timeout:5000,idle_in_transaction_session_timeout:15000,application_name:'r37c_v4_appointment_'+kind};
 return Object.freeze({async begin(){
  need(process.env.NODE_TLS_REJECT_UNAUTHORIZED!=='0'&&!Object.keys(process.env).some(k=>/^PG/i.test(k)));
  const c=new Client({...config,ssl:{...config.ssl,ca:Buffer.from(config.ssl.ca)}});let ended=false,bad=false,active=false;
  c.on('error',()=>{bad=true});
  async function q(sql,params=[]){need(!ended&&!bad);const r=await c.query(sql,params);need(!bad);return r}
  async function one(sql,params=[]){const r=await q(sql,params);need(Array.isArray(r.rows)&&r.rows.length===1&&Object.hasOwn(r.rows[0],'value'));return r.rows[0].value}
  const close=async()=>{if(!ended){ended=true;await c.end()}};
  const finish=async cmd=>{need(active);active=false;const r=await q(cmd);need(r.command===cmd);return cmd};
  try{
   await c.connect();need(await one(identity,[config.database,config.user])===true);need(await one(membership,[role])===true);
   need((await q('BEGIN ISOLATION LEVEL READ COMMITTED')).command==='BEGIN');active=true;
   await q('SET LOCAL ROLE '+role);await q('SET LOCAL search_path=pg_catalog');await q("SET LOCAL lock_timeout='2s'");
   need(await one("SELECT (current_user=$1 AND current_setting('transaction_isolation')='read committed') AS value",[role])===true);
   const call=(sql,params)=>{need(active);return one(sql,params)};
   const tx={rollback:()=>finish('ROLLBACK'),close};
   if(persona){
    tx.commit=()=>finish('COMMIT');
    tx.check=(v,c)=>call(pcall('check'),args(v,c));
    tx.checkKeys=async b=>{need(active&&!ended&&!bad);const result=await readKeys(b);need(active&&!ended&&!bad&&result!==null&&typeof result==='object'&&!Array.isArray(result));return result};
    tx.readApproval=id=>call('SELECT persona_admin.private_v4_appointment_read_approval($1::uuid) AS value',[uuid(id)]);
    if(prepare)tx.prepare=(v,c)=>call(pcall('prepare'),args(v,c));
    else{tx.record=(v,c)=>call(pcall('record'),args(v,c));tx.readRecord=id=>call('SELECT persona_admin.private_v4_appointment_read_record($1::uuid) AS value',[uuid(id)]);}
   }else{
    tx.actor=(ref,b)=>call('SELECT civilization_auth.private_v4_appointment_actor($1::text,$2::jsonb) AS value',[digest(ref),json(b,8192)]);
    tx.target=b=>call('SELECT civilization_auth.private_v4_appointment_target($1::jsonb) AS value',[json(b,8192)]);
   }
   return Object.freeze(tx);
  }catch{try{await close()}catch{}throw deny()}
 }});
}
