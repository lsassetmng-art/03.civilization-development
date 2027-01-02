// Fixed support functions after the R3 removal of the old issuing grants.
import {isIP} from 'node:net';
import {isDeepStrictEqual,types} from 'node:util';
import {createAuthRepository} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-password-service.mjs';
import {createOsHandoffService} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-os-handoff.mjs';
const need=x=>{if(!x)throw Error('AUTH_OWNER_SUPPORT_HOLD')};
const exact=(x,ks)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return[k,d.value]}))};
const role='civilization_auth_runtime';
// The nine allowed signatures are pinned from the recovered baseline SQL, not runtime introspection alone.
const pins=Object.freeze([
 ['read_password_credential','text','6cb9c6bb3d3a2719b509d10deccb676d'],['resolve_session','text','1c6cdcbd5a5347d719588a56da36a24e'],['atomic_logout_v1','text, uuid','fc4cc8c506a21966646f4f70548220a2'],['reserve_auth_attempt','text, text, text','696e693e5a035c72748209fab11c0f85'],['read_current_registration_documents','','452c81359023b91a982b747eb890b90b'],['record_password_login_denied','uuid','8a59a5b59f555c330c003956adc3ded9'],['issue_os_handoff','text, text, text, text, text','5d4f07775810c27709cf46efe768a1cc'],['consume_os_handoff','text, text, text, text','ff9194610cd298b8fb04896d206780d6'],['resolve_os_handoff_session_v2','text, text','3dd7ba8c1baff1a33a2c9630eddd92dc']
].map(Object.freeze));
export const ownerSupportPins=pins;
const fixedQueries=Object.freeze({
 'SELECT civilization_auth.reserve_auth_attempt($1,$2,$3) AS allowed':3,
 'SELECT * FROM civilization_auth.read_current_registration_documents()':0,
 'SELECT * FROM civilization_auth.read_password_credential($1)':1,
 'SELECT * FROM civilization_auth.resolve_session($1)':1,
 'SELECT civilization_auth.revoke_session($1,$2::uuid) AS revoked':2,
 'SELECT civilization_auth.record_password_login_denied($1::uuid)':1,
 'SELECT civilization_auth.issue_os_handoff($1,$2,$3,$4,$5) AS expires_at':5,
 'SELECT * FROM civilization_auth.resolve_os_handoff_session_v2($1,$2)':2,
 'SELECT * FROM civilization_auth.consume_os_handoff($1,$2,$3,$4)':4
});
const login="SELECT (current_database()=$1 AND session_user=$2 AND current_user=session_user AND current_setting('server_version_num')::int BETWEEN 170000 AND 179999 AND EXISTS(SELECT 1 FROM pg_stat_ssl WHERE pid=pg_backend_pid() AND ssl)) AS value";
const membership="SELECT (l.rolcanlogin AND NOT l.rolinherit AND NOT l.rolsuper AND NOT l.rolbypassrls AND NOT l.rolcreaterole AND NOT l.rolcreatedb AND NOT l.rolreplication AND (SELECT count(*) FROM pg_auth_members x WHERE x.member=l.oid)=1 AND EXISTS(SELECT 1 FROM pg_auth_members m JOIN pg_roles e ON e.oid=m.roleid WHERE m.member=l.oid AND e.rolname=$1 AND NOT m.admin_option AND NOT m.inherit_option AND m.set_option AND NOT e.rolcanlogin AND NOT e.rolinherit AND NOT e.rolsuper AND NOT e.rolbypassrls AND NOT e.rolcreaterole AND NOT e.rolcreatedb AND NOT e.rolreplication AND NOT EXISTS(SELECT 1 FROM pg_auth_members x WHERE x.member=e.oid))) AS value FROM pg_roles l WHERE l.rolname=session_user";
const acl=`WITH expected AS (SELECT * FROM unnest($1::text[],$2::text[],$3::text[]) AS e(name,args,pin)), accessible AS (SELECT n.nspname,p.proname,pg_catalog.oidvectortypes(p.proargtypes) AS args,p.prosrc,p.prosecdef,p.proconfig,p.prokind,r.rolname AS owner FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace JOIN pg_catalog.pg_roles r ON r.oid=p.proowner WHERE n.nspname IN ('civilization_auth','civilization_auth_coord','civilization_oauth_flow') AND has_function_privilege(current_user,p.oid,'EXECUTE')) SELECT (has_schema_privilege(current_user,'civilization_auth','USAGE') AND NOT EXISTS(SELECT 1 FROM pg_namespace n WHERE n.nspname IN ('civilization_auth','civilization_auth_coord','civilization_oauth_flow') AND has_schema_privilege(current_user,n.oid,'CREATE')) AND (SELECT count(*) FROM accessible)=9 AND (SELECT count(*) FROM accessible a JOIN expected e ON a.nspname='civilization_auth' AND a.proname=e.name AND a.args=e.args WHERE a.owner='civilization_auth_owner' AND a.prokind='f' AND a.prosecdef AND a.proconfig=ARRAY['search_path=pg_catalog, pg_temp'] AND md5(a.prosrc)=e.pin)=9 AND NOT EXISTS(SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid=c.relnamespace WHERE n.nspname IN ('civilization_auth','civilization_auth_coord','civilization_oauth_flow') AND (CASE WHEN c.relkind='S' THEN has_sequence_privilege(current_user,c.oid,'USAGE,SELECT,UPDATE') WHEN c.relkind IN ('r','p','v','m','f') THEN has_table_privilege(current_user,c.oid,'SELECT,INSERT,UPDATE,DELETE,TRUNCATE,REFERENCES,TRIGGER,MAINTAIN') OR has_any_column_privilege(current_user,c.oid,'SELECT,INSERT,UPDATE,REFERENCES') ELSE false END))) AS value`;
export function createOwnerSupportPgPort(config,Client){
 const c=exact(config,['host','port','database','user','password','ca']);need(typeof Client==='function'&&typeof c.host==='string'&&c.host.length<=253&&!isIP(c.host)&&/^[A-Za-z0-9.-]+$/.test(c.host)&&Number.isInteger(c.port)&&c.port>=1&&c.port<=65535&&typeof c.database==='string'&&/^[a-zA-Z0-9_-]{1,63}$/.test(c.database)&&typeof c.user==='string'&&/^[a-z_][a-z0-9_]{0,62}$/.test(c.user)&&!c.user.startsWith('civilization_auth_')&&!c.user.startsWith('civilization_oauth_')&&typeof c.password==='string'&&c.password.length>0&&c.password.length<=16384&&(Buffer.isBuffer(c.ca)||typeof c.ca==='string')&&c.ca.length>0&&c.ca.length<=1048576);const ca=Buffer.from(c.ca);
 async function query(sql,args=[]){
  need(Object.hasOwn(fixedQueries,sql)&&Array.isArray(args)&&args.length===fixedQueries[sql]&&process.env.NODE_TLS_REJECT_UNAUTHORIZED!=='0'&&!Object.keys(process.env).some(k=>/^PG/i.test(k)));
  const db=new Client({host:c.host,port:c.port,database:c.database,user:c.user,password:c.password,ssl:{ca:Buffer.from(ca),rejectUnauthorized:true},connectionTimeoutMillis:5000,query_timeout:15000,statement_timeout:10000,idle_in_transaction_session_timeout:15000,application_name:'civilization-auth-owner-support-v2'});let active=false,commitSent=false,done=false,clean=true,bad=false,value;db.on('error',()=>{bad=true});
  const q=async(s,a=[])=>{need(!bad);const r=await db.query(s,a);need(!bad);return r};
  const one=async(s,a=[])=>{const r=await q(s,a);need(Array.isArray(r.rows)&&r.rows.length===1);return exact(r.rows[0],['value']).value};
  const id=async()=>{const r=await q("SELECT pg_backend_pid() AS pid,pg_current_xact_id()::text AS xid,(current_user=$1 AND current_setting('transaction_isolation')='read committed') AS ok",[role]);need(r.rows.length===1);const i=exact(r.rows[0],['pid','xid','ok']);need(i.ok===true&&Number.isInteger(i.pid)&&i.pid>0&&typeof i.xid==='string'&&/^[1-9][0-9]*$/.test(i.xid));return i};
  try{await db.connect();need(await one(login,[c.database,c.user])===true&&await one(membership,[role])===true);need((await q('BEGIN ISOLATION LEVEL READ COMMITTED')).command==='BEGIN');active=true;await q('SET LOCAL ROLE '+role);await q('SET LOCAL search_path=pg_catalog');await q("SET LOCAL lock_timeout='3s'");const before=await id();need(await one(acl,[0,1,2].map(i=>pins.map(p=>p[i])))===true);value=await q(sql==='SELECT civilization_auth.revoke_session($1,$2::uuid) AS revoked'?'SELECT civilization_auth.atomic_logout_v1($1,$2::uuid) AS revoked':sql,args);need(Array.isArray(value.rows)&&isDeepStrictEqual(await id(),before));commitSent=true;need((await q('COMMIT')).command==='COMMIT');active=false;done=true}catch{done=false}finally{if(active&&!commitSent)try{need((await q('ROLLBACK')).command==='ROLLBACK')}catch{clean=false}try{await db.end()}catch{clean=false}}
  need(done&&clean&&!bad);return value;
 }
 const raw=createAuthRepository({query}),repository=Object.freeze(Object.fromEntries(['reserve','documents','credential','resolve','revoke','denied'].map(n=>[n,raw[n]])));
 return Object.freeze({repository,handoff:createOsHandoffService({query})});
}
