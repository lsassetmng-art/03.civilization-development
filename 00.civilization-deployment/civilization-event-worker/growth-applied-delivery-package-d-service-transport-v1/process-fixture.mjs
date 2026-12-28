// Synthetic PostgreSQL adapter for the disposable Linux test. Not imported by main.mjs.
import {readFileSync,appendFileSync} from 'node:fs';import net from 'node:net';import {startRoleService} from './service.mjs';import {createRoleClient} from './role-ipc.mjs';import {composeRoleTransport} from './coordinator.mjs';import {createServiceStageRuntime} from './runtime.mjs';
const [mode,...args]=process.argv.slice(2);const j=p=>JSON.parse(readFileSync(p,'utf8'));
try{
 if(mode==='server'){const [config,fixture,events]=args;const f=j(fixture),role=j(config).role;let next=0;
 class Client{constructor(c){this.c=c;this.pid=++next;this.xid=String(100+next);if(c.user!==role||c.password!=='synthetic-'+role||!c.ssl.rejectUnauthorized)throw Error('CONFIG');}on(){}async connect(){}async end(){appendFileSync(events,'END\n')}async query(q,a=[]){const rows=value=>({rows:[{value}]});const key=q.startsWith('SELECT (current_database')?'TLS':q.startsWith('SELECT (l.rolcanlogin')?'MEMBER':q.startsWith('SELECT pg_backend_pid()')?'IDENT':q.match(/\.c_(?:transport|recovery)_(\w+)_v1\(/)?.[1]??q;appendFileSync(events,key+'\n');if(['TLS','MEMBER'].includes(key))return rows(true);if(key==='IDENT')return {rows:[{pid:this.pid,xid:this.xid,ok:true}]};if(q.startsWith('BEGIN'))return {command:'BEGIN'};if(q.startsWith('SET LOCAL'))return {command:'SET'};if(q==='COMMIT'){if(f.lost===role)throw Error('lost');return {command:'COMMIT'}}if(q==='ROLLBACK')return {command:'ROLLBACK'};if(['lock','pin'].includes(key))return rows(true);if(key==='session')return rows('session');if(key==='reservation')return rows({...f.request,state:'committed',reserved_at:100});if(key==='issue')return rows({state:'issued',body:f.proof.body,proof:f.proof});if(key==='dispatch')return rows({state:'claimed',signed_sha256:f.proof.signed_sha256});if(key==='write')return rows({stage:f.request.selector.stage});if(key==='receipt')return rows({selector:JSON.parse(a[0]),owner:role.slice(0,-7),state:'absent',recorded_at:null});throw Error('SQL');}}
 const s=await startRoleService({configPath:config,Client});process.once('SIGTERM',async()=>{await s.close();process.exitCode=0});console.log('READY');
 }else if(mode==='read'){try{readFileSync(args[0]);console.log('READ_ALLOWED')}catch(e){if(e.code!=='EACCES')throw e;console.log('READ_DENIED')}}
 else if(mode==='socket-denied'){await new Promise((r,k)=>{const s=net.createConnection(args[0]);s.on('error',e=>e.code==='EACCES'?r():k(e));s.on('connect',()=>{s.destroy();k(Error('SOCKET_ALLOWED'))})});console.log('SOCKET_DENIED')}
 else if(mode==='run'){const f=j(args[0]),open=k=>createRoleClient(k,f.endpoints[k])(),t=composeRoleTransport(open);let r;
  if(args[1]==='wrong-role'){try{await createRoleClient('issuer',f.endpoints.peer)();throw Error('WRONG_ROLE_ACCEPTED')}catch(e){if(e.message==='WRONG_ROLE_ACCEPTED')throw e;r='DENIED'}}
  if(args[1]==='issue')r=await t.runIssue('persona',async p=>{if(await p.authority.persona.requirePin('fixture','a'.repeat(64))!==true)throw Error('PIN');return 42});
  if(args[1]==='write')r=await t.runWrite(args[2],p=>p.destination.write({request:f.request,proof:f.proof,raw:'{}'}));
  if(args[1]==='rollback')r=await t.runIssue('persona',()=>{throw Error('FAIL')});
  if(args[1]==='reader'){const c=await open(args[2]);try{r=await c.read(f.request.selector)}finally{await c.close()}}
  if(args[1]==='abandon'){const c=await open('issuer');await c.lock();process.exit(0)}
  if(args[1]==='raw'){await new Promise((resolve,reject)=>{const s=net.createConnection(f.endpoints.peer.path);let n=0;s.on('connect',()=>s.write('{"id":1,"method":"begin","args":["peer"]}\n'));s.on('data',()=>{if(++n===1)s.write('{"id":2,"method":"write","args":[{},"x"]}\n');else reject(Error('UNEXPECTED_RESPONSE'))});s.on('close',()=>resolve());s.on('error',reject)});r='DENIED'}
  if(args[1]==='compose'){const cfg=j(args[2]);const rt=createServiceStageRuntime({...cfg,clock:()=>100});if(typeof rt.execute!=='function')throw Error('COMPOSE');r='COMPOSED'}
  console.log(JSON.stringify(r));
 }else throw Error('MODE');
}catch{console.error('FIXTURE_HOLD');process.exitCode=2}
