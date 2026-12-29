import test,{before,after} from 'node:test';
import assert from 'node:assert/strict';
import tls from 'node:tls';
import {once,EventEmitter} from 'node:events';
import {openRoleTransaction} from './frozen/growth-applied-delivery-package-d-service-transport-v1/role-db.mjs';
import {mkdtempSync,readFileSync,rmSync} from 'node:fs';
import {tmpdir} from 'node:os';
import {join} from 'node:path';
import {execFileSync} from 'node:child_process';
import {openFixtureCommitClient} from './fixture-commit-client.mjs';
import {openCommitFixtureControl,createCommitControlClient} from './commit-fixture-control.mjs';
import {randomUUID} from 'node:crypto';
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
const kind=side=>side==='persona'?'dispatch':'relay';
const operation=side=>({raw:'synthetic',request:{selector:{deployment:'fixture',intent_id:randomUUID(),world:'business',event_id:randomUUID(),wire_sha256:'a'.repeat(64),stage:side==='persona'?'consume_intent':'write_source_receipt',operation_id:randomUUID(),operation_sha256:'b'.repeat(64),grant_id:null,grant_sha256:null},manifest_sha256:'c'.repeat(64),command_sha256:'d'.repeat(64),expires_at:2000000000},proof:{signed_sha256:'e'.repeat(64)}});
async function scenario(side,fn,{badAdmin=false}={}){
 const received=[],sockets=new Set();let commits=0,rollbacks=0,inspected=0;
 const server=tls.createServer({key,cert},s=>{sockets.add(s);s.on('error',()=>{});s.on('close',()=>sockets.delete(s));let buf='';s.on('data',b=>{buf+=b.toString();let i;while((i=buf.indexOf('\n'))>=0){const [q,a]=JSON.parse(buf.slice(0,i));buf=buf.slice(i+1);received.push(q);let r={command:q.startsWith('BEGIN')?'BEGIN':q};if(q.startsWith('SELECT ')&&q.endsWith(' AS value')||q.startsWith('SELECT (l.rolcanlogin'))r={rows:[{value:true}]};if(q===sql)r={rows:[{pid,xid,ok:a[0]===sides[side].role}]};if(q==='COMMIT')commits++;if(q==='ROLLBACK')rollbacks++;s.write(JSON.stringify(r)+'\n')}})});
 server.listen(0,'127.0.0.1');await once(server,'listening');const targetPort=server.address().port;
 const control=await openCommitFixtureControl({inspect:async m=>{inspected++;assert.equal(m.side,side);const t={pid:badAdmin?pid+1:pid,xid,started:'fixture-time'};return {p:t,b:t}}});const callbacks=createCommitControlClient(control.config);
 const factory=await openFixtureCommitClient({Client:SyntheticClient,kind:kind(side),targetPort,...callbacks,deadlineMs:1500});const {role,application_name,...rest}=sides[side],cfg={...rest,host:'127.0.0.1',port:targetPort,password:'synthetic',ca:cert};let tx;
 try{tx=await openRoleTransaction(kind(side),cfg,factory.Client);await fn({tx,control,callbacks,received,commits:()=>commits,rollbacks:()=>rollbacks,inspected:()=>inspected})}finally{await tx?.close();await factory.close();await control.close();for(const s of sockets)s.destroy();await new Promise(r=>server.close(r))}
}
for(const side of Object.keys(sides))for(const direction of ['toServer','toClient'])test(`${side} ${direction}: actual fixed write and final identity through real TLS`,async()=>scenario(side,async x=>{const op=operation(side);await x.tx.write(op,op.proof.signed_sha256);x.control.plan({side,operation_id:op.request.selector.operation_id,direction});await x.tx.check();await assert.rejects(x.tx.finish('COMMIT'));const proof=x.control.result();assert.equal(proof.cut.operation_id,op.request.selector.operation_id);assert.equal(proof.cut.direction,direction);assert.equal(proof.cut.pid,pid);assert.equal(proof.cut.xid,xid);assert(proof.cut.blockedBytes>0);assert.equal(x.inspected(),1);assert.equal(x.commits(),direction==='toClient'?1:0);assert.equal(x.received.filter(q=>q.includes('.c_transport_write_v1(')).length,1);await assert.rejects(x.tx.finish('COMMIT'));assert.equal(x.commits(),direction==='toClient'?1:0)}));
for(const side of Object.keys(sides))test(`${side}: ordinary write has no fault and commits once`,async()=>scenario(side,async x=>{const op=operation(side);await x.tx.write(op,op.proof.signed_sha256);assert.equal(await x.tx.finish('COMMIT'),'COMMIT');assert.equal(x.commits(),1);assert.equal(x.inspected(),0);assert.throws(()=>x.control.result(),/RESULT/)}));
test('non-write transaction commits normally; cannot produce cut proof',async()=>scenario('persona',async x=>{assert.equal(await x.tx.finish('COMMIT'),'COMMIT');assert.equal(x.commits(),1);assert.equal(x.inspected(),0);assert.throws(()=>x.control.result(),/RESULT/)}));
test('wrong planned operation fails closed before COMMIT',async()=>scenario('persona',async x=>{const op=operation('persona');await x.tx.write(op,op.proof.signed_sha256);x.control.plan({side:'persona',operation_id:randomUUID(),direction:'toClient'});await assert.rejects(x.tx.finish('COMMIT'));assert.equal(x.commits(),0);assert.equal(x.inspected(),0);assert.throws(()=>x.control.result(),/RESULT/)}));
test('independent PID mismatch denies cut before COMMIT',async()=>scenario('civilization',async x=>{const op=operation('civilization');await x.tx.write(op,op.proof.signed_sha256);x.control.plan({side:'civilization',operation_id:op.request.selector.operation_id,direction:'toServer'});await assert.rejects(x.tx.finish('COMMIT'));assert.equal(x.commits(),0);assert.equal(x.inspected(),1);assert.throws(()=>x.control.result(),/RESULT/)},{badAdmin:true}));
test('rollback after a write does not arm or send COMMIT',async()=>scenario('persona',async x=>{const op=operation('persona');await x.tx.write(op,op.proof.signed_sha256);assert.equal(await x.tx.finish('ROLLBACK'),'ROLLBACK');assert.equal(x.commits(),0);assert.equal(x.rollbacks(),1);assert.equal(x.inspected(),0)}));
test('control rejects incorrect token, repeated plan and fabricated report',async()=>{const control=await openCommitFixtureControl({inspect:async()=>({})});try{const op=operation('persona').request.selector.operation_id;const meta={side:'persona',operation_id:op,pid,xid};await assert.rejects(createCommitControlClient({...control.config,token:'0'.repeat(64)}).decide(meta));control.plan({side:'persona',operation_id:op,direction:'toClient'});assert.throws(()=>control.plan({side:'persona',operation_id:op,direction:'toClient'}));await assert.rejects(createCommitControlClient(control.config).report({...meta,direction:'toClient',blockedBytes:1,cut:true}));assert.throws(()=>control.result(),/RESULT/)}finally{await control.close()}});
