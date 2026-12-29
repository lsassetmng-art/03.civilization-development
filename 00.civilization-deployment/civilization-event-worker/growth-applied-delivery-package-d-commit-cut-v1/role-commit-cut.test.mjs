import test,{before,after} from 'node:test';
import assert from 'node:assert/strict';
import tls from 'node:tls';
import {once,EventEmitter} from 'node:events';
import {openRoleTransaction} from './frozen/growth-applied-delivery-package-d-service-transport-v1/role-db.mjs';
import {mkdtempSync,readFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {execFileSync} from 'node:child_process';
import {createRoleCommitCutProbe} from './role-commit-cut.mjs';
const sql="SELECT pg_backend_pid() AS pid,pg_current_xact_id()::text AS xid,(current_user=$1 AND current_setting('transaction_isolation')='read committed') AS ok";
const pid=43210,xid='4294967310';
const sides={persona:{role:'r37c_c_persona_dispatch_v1',application_name:'r37c_c_dedicated_dispatch',user:'r37c_c_test_dispatch',database:'r37c_registry_fixture'},civilization:{role:'r37c_c_civ_relay_v1',application_name:'r37c_c_dedicated_relay',user:'r37c_c_test_relay',database:'r37c_a_civ_fixture'}};
let dir,key,cert;
before(()=>{dir=mkdtempSync(join(tmpdir(),'r37d-cut-test-'));execFileSync('openssl',['req','-x509','-newkey','rsa:2048','-nodes','-keyout',join(dir,'key'),' -out'.trim(),join(dir,'cert'),'-days','1','-subj','/CN=localhost','-addext','subjectAltName=DNS:localhost,IP:127.0.0.1'],{stdio:'ignore'});key=readFileSync(join(dir,'key'));cert=readFileSync(join(dir,'cert'))});
after(()=>{if(dir)rmSync(dir,{recursive:true,force:true})});
// TLS transport is real. The line protocol and transaction results are synthetic, not PostgreSQL.
class SyntheticClient extends EventEmitter{
 constructor(cfg){super();this.cfg=cfg;this.processID=pid;this.pending=null;this.buf=''}
 async connect(){this.s=tls.connect({host:this.cfg.host,port:this.cfg.port,ca:this.cfg.ssl.ca,rejectUnauthorized:this.cfg.ssl.rejectUnauthorized,servername:'localhost'});this.s.on('error',e=>this.fail(e));this.s.on('close',()=>this.fail(Error('TCP_CLOSED')));this.s.on('data',b=>{this.buf+=b.toString();const i=this.buf.indexOf('\n');if(i>=0){const p=this.pending;this.pending=null;const v=JSON.parse(this.buf.slice(0,i));this.buf=this.buf.slice(i+1);p?.resolve(v)}});await once(this.s,'secureConnect')}
 fail(e){const p=this.pending;this.pending=null;p?.reject(e)}
 query(q,a){return new Promise((resolve,reject)=>{assert(!this.pending);this.pending={resolve,reject};this.s.write(JSON.stringify([q,a])+'\n')})}
 async end(){this.s?.destroy()}
}
async function setup(side,fn,{wrongXid=false}={}){
 const received=[];let commits=0;const sockets=new Set();const server=tls.createServer({key,cert},s=>{sockets.add(s);s.on('error',()=>{});s.on('close',()=>sockets.delete(s));let buf='';s.on('data',b=>{buf+=b.toString();let i;while((i=buf.indexOf('\n'))>=0){const [q,a]=JSON.parse(buf.slice(0,i));buf=buf.slice(i+1);received.push(q);let r={command:q.startsWith('BEGIN')?'BEGIN':q};if(q.startsWith('SELECT ')&&q.endsWith(' AS value')||q.startsWith('SELECT (l.rolcanlogin'))r={rows:[{value:true}]};if(q===sql)r={rows:[{pid,xid:wrongXid?'999':xid,ok:a[0]===sides[side].role}]};if(q==='COMMIT')commits++;s.write(JSON.stringify(r)+'\n')}})});
 server.listen(0,'127.0.0.1');await once(server,'listening');const targetPort=server.address().port;const probe=await createRoleCommitCutProbe({Client:SyntheticClient,side,targetPort,deadlineMs:1500});const {role,...rest}=sides[side];const cfg={...rest,host:'127.0.0.1',port:targetPort,ssl:{ca:cert,rejectUnauthorized:true}};let c;
 try{await fn({probe,cfg,role,received,commits:()=>commits,async connect(){c=new probe.Client(cfg);await c.connect();return c}})}finally{await c?.end();await probe.close();for(const s of sockets)s.destroy();await new Promise(r=>server.close(r))}
}
for(const side of Object.keys(sides))for(const direction of ['toServer','toClient'])test(`${side} ${direction}: real TLS cut only at COMMIT`,async()=>setup(side,async x=>{const c=await x.connect();await c.query('BEGIN',[]);x.probe.arm({pid,xid,direction});await c.query(sql,[x.role]);await assert.rejects(c.query('COMMIT',[]),/TCP_CLOSED|socket|ECONN/);const e=x.probe.assertCut();assert.deepEqual({side:e.side,pid:e.pid,xid:e.xid,direction:e.direction,cut:e.cut},{side,pid,xid,direction,cut:true});assert(e.blockedBytes>0);assert.equal(x.commits(),direction==='toClient'?1:0);assert.deepEqual(x.received,direction==='toClient'?['BEGIN',sql,'COMMIT']:['BEGIN',sql]);await assert.rejects(c.query('COMMIT',[]),/NO_REPLAY/);assert.equal(x.commits(),direction==='toClient'?1:0)}));
test('wrong role, database, port and TLS denied before client construction',async()=>setup('persona',async x=>{for(const change of [{user:'other'},{database:'other'},{application_name:'other'},{port:x.cfg.port+1},{host:'example.com'},{ssl:{ca:cert,rejectUnauthorized:false}}])assert.throws(()=>new x.probe.Client({...x.cfg,...change}),/CLIENT_SCOPE/);await x.connect();assert.throws(()=>new x.probe.Client(x.cfg),/CLIENT_SCOPE/)}));
test('wrong PID, XID format and direction denied',async()=>setup('civilization',async x=>{await x.connect();for(const input of [{pid:pid+1,xid,direction:'toServer'},{pid,xid:'0',direction:'toServer'},{pid,xid,direction:'wrong'}])assert.throws(()=>x.probe.arm(input),/ARM_SCOPE/);assert.throws(()=>x.probe.assertCut(),/NO_CUT_PROOF/)}));
test('unarmed COMMIT never forwarded',async()=>setup('persona',async x=>{const c=await x.connect();await assert.rejects(c.query('COMMIT',[]),/COMMIT_SCOPE/);assert.throws(()=>x.probe.arm({pid,xid,direction:'toClient'}),/ARM_SCOPE/);assert.equal(x.commits(),0);assert.throws(()=>x.probe.assertCut(),/NO_CUT_PROOF/)}));
test('final identity required before COMMIT',async()=>setup('persona',async x=>{const c=await x.connect();x.probe.arm({pid,xid,direction:'toClient'});await assert.rejects(c.query('COMMIT',[]),/COMMIT_SCOPE/);assert.equal(x.commits(),0)}));
test('wrong final XID denied without cut proof',async()=>setup('civilization',async x=>{const c=await x.connect();x.probe.arm({pid,xid,direction:'toClient'});await assert.rejects(c.query(sql,[x.role]),/FINAL_IDENTITY/);await assert.rejects(c.query('COMMIT',[]),/COMMIT_SCOPE/);assert.throws(()=>x.probe.assertCut(),/NO_CUT_PROOF/);assert.equal(x.commits(),0)},{wrongXid:true}));
test('unrelated query and repeated arm denied; rollback remains possible',async()=>setup('civilization',async x=>{const c=await x.connect();x.probe.arm({pid,xid,direction:'toServer'});assert.throws(()=>x.probe.arm({pid,xid,direction:'toClient'}),/ARM_SCOPE/);await assert.rejects(c.query('SELECT 1',[]),/FINAL_IDENTITY_SQL/);assert.equal((await c.query('ROLLBACK',[])).command,'ROLLBACK');assert.throws(()=>x.probe.arm({pid,xid,direction:'toClient'}),/ARM_SCOPE/);assert.equal(x.commits(),0);assert.throws(()=>x.probe.assertCut(),/NO_CUT_PROOF/)}));

for(const side of Object.keys(sides))for(const direction of ['toServer','toClient'])test(`${side} ${direction}: exact role-db finish integration`,async()=>setup(side,async x=>{const tx=await openRoleTransaction(side==='persona'?'dispatch':'relay',{host:x.cfg.host,port:x.cfg.port,database:x.cfg.database,user:x.cfg.user,password:'synthetic-only',ca:cert},x.probe.Client);try{assert.equal(await tx.check(),true);x.probe.arm({pid,xid,direction});await assert.rejects(tx.finish('COMMIT'),/TCP_CLOSED|socket|ECONN/);assert.equal(x.probe.assertCut().direction,direction);await assert.rejects(tx.finish('COMMIT'),/DENIED/);assert.equal(x.commits(),direction==='toClient'?1:0);assert.equal(x.received.filter(q=>q==='COMMIT').length,direction==='toClient'?1:0)}finally{await tx.close()}}));
