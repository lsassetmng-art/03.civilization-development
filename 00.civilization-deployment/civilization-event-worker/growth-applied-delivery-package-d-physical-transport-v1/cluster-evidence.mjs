// AWS disposable cluster gate only. No production addresses, no credentials, no writes.
import {execFileSync} from 'node:child_process';
import {lstatSync,realpathSync} from 'node:fs';
import {resolve,join,relative,isAbsolute} from 'node:path';
import {userInfo} from 'node:os';
const fail=()=>{throw Error('R37D_PHYSICAL_CLUSTER_DENIED')};
const need=x=>{if(!x)fail()};
const keys=['database','data_directory','port','version','system_identifier','postmaster_started','local_socket','superuser'];
const specKeys=['database','data_directory','socket_directory','port'];
const exact=(v,k)=>{need(v&&Object.getPrototypeOf(v)===Object.prototype&&Reflect.ownKeys(v).length===k.length);for(const n of k){const d=Object.getOwnPropertyDescriptor(v,n);need(d?.enumerable&&Object.hasOwn(d,'value'))}return v};
const port=x=>Number.isInteger(x)&&x>1024&&x<=65535;
const under=(root,p)=>{const r=relative(root,p);return !!r&&r!=='..'&&!r.startsWith('../')&&!isAbsolute(r)};
const path=(x)=>typeof x==='string'&&isAbsolute(x)&&resolve(x)===x&&/^[A-Za-z0-9_./-]+$/.test(x);
const databases={persona:'r37c_registry_fixture',civilization:'r37c_a_civ_fixture'};
export const READ_CLUSTER_SQL=`BEGIN READ ONLY;
SELECT json_build_object('database',current_database(),'data_directory',current_setting('data_directory'),'port',current_setting('port')::int,'version',current_setting('server_version_num')::int,'system_identifier',(pg_control_system()).system_identifier::text,'postmaster_started',pg_postmaster_start_time()::text,'local_socket',inet_server_addr() IS NULL,'superuser',(SELECT rolsuper FROM pg_roles WHERE rolname=current_user))::text;
ROLLBACK;`;
function spec(root,x,side){exact(x,specKeys);need(path(root)&&path(x.data_directory)&&path(x.socket_directory)&&under(root,x.data_directory)&&under(root,x.socket_directory)&&x.database===databases[side]&&port(x.port));return x}
function row(s,v){exact(v,keys);need(v.database===s.database&&v.data_directory===s.data_directory&&v.port===s.port&&v.version===170011&&typeof v.system_identifier==='string'&&/^[1-9][0-9]{0,19}$/.test(v.system_identifier)&&BigInt(v.system_identifier)<=18446744073709551615n&&typeof v.postmaster_started==='string'&&v.postmaster_started.length>0&&v.local_socket===true&&v.superuser===true);return v}
export function validatePhysicalEvidence(root,specs,observations){exact(specs,['persona','civilization']);exact(observations,['persona','civilization']);const p=spec(root,specs.persona,'persona'),c=spec(root,specs.civilization,'civilization');need(p.port!==c.port&&p.data_directory!==c.data_directory&&p.socket_directory!==c.socket_directory&&!under(p.data_directory,c.data_directory)&&!under(c.data_directory,p.data_directory)&&!under(p.socket_directory,c.socket_directory)&&!under(c.socket_directory,p.socket_directory));const a=row(p,observations.persona),b=row(c,observations.civilization);need(a.system_identifier!==b.system_identifier);return Object.freeze({persona:Object.freeze({...a}),civilization:Object.freeze({...b}),scope:'ISOLATED_PHYSICAL_CLUSTER_IDENTITY_ONLY'})}
function realDir(x){need(path(x)&&lstatSync(x).isDirectory()&&realpathSync(x)===x)}
export function readPhysicalEvidence({root,specs,psql}){need(path(psql)&&lstatSync(psql).isFile()&&realpathSync(psql)===psql);realDir(root);exact(specs,['persona','civilization']);const env={PATH:'/usr/bin:/bin',LC_ALL:'C',PGCONNECT_TIMEOUT:'3',PGOPTIONS:'-c statement_timeout=5000 -c lock_timeout=1000',PGPASSFILE:'/dev/null'};const observations={};for(const side of ['persona','civilization']){const s=spec(root,specs[side],side);realDir(s.data_directory);realDir(s.socket_directory);const socket=join(s.socket_directory,'.s.PGSQL.'+s.port);need(lstatSync(socket).isSocket());const out=execFileSync(psql,['-X','-w','-qAt','-v','ON_ERROR_STOP=1','-h',s.socket_directory,'-p',String(s.port),'-U',userInfo().username,'-d',s.database,'-c',READ_CLUSTER_SQL],{env,encoding:'utf8',timeout:8000,maxBuffer:8192,stdio:['ignore','pipe','pipe']}).trim();need(out.split('\n').length===1);observations[side]=JSON.parse(out)}return validatePhysicalEvidence(root,specs,observations)}
