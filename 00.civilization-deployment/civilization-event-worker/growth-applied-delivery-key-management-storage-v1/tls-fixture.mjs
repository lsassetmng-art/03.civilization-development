// AWS disposable-cluster integration only. Fixture login and owner membership are never production configuration.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import pg from 'pg';
import {fixture} from './fixture.mjs';
import {bindManagementStorage} from './management-port.mjs';
const [work,portText]=process.argv.slice(2),port=Number(portText);
assert(work&&Number.isInteger(port)&&port>0&&port<=65535);
const ca=readFileSync(work+'/db/server.crt'),password=readFileSync(work+'/management-fixture-password','utf8').trim(),db='r37c_registry_fixture';
const conf={host:'127.0.0.1',port,database:db,user:'r37c_management_fixture_login',password,ssl:{ca,rejectUnauthorized:true},connectionTimeoutMillis:5000,statement_timeout:20000,query_timeout:25000};
const clients=[];const c=async (config)=>{const x=new pg.Client(config);clients.push(x);x.on('error',()=>{});await x.connect();return x;};
async function begin(name){const x=await c({...conf,application_name:name});const r=await x.query("SELECT current_user AS u,session_user AS s, current_database() AS d, (SELECT ssl FROM pg_stat_ssl WHERE pid=pg_backend_pid()) AS tls");assert.deepEqual(r.rows,[{u:conf.user,s:conf.user,d:db,tls:true}]);await assert.rejects(x.query('SELECT * FROM persona_r37c_management.management_evidence'),e=>e.code==='42501');assert.equal((await x.query('BEGIN ISOLATION LEVEL READ COMMITTED')).command,'BEGIN');await x.query('SET LOCAL ROLE persona_r37c_management_owner_v1');return x;}
const f=fixture(),x=f.r1,bind=client=>bindManagementStorage(client.query.bind(client),async()=>x.context);
try{
 const ctrl=await c({host:work+'/s',port,database:db,user:'postgres',ssl:false});
 // Confirm isolated server, not merely a successful TLS handshake.
 const id=await ctrl.query("SELECT current_setting('data_directory') AS dir,current_setting('listen_addresses') AS addr,current_setting('server_version_num') AS ver");assert.deepEqual(id.rows,[{dir:work+'/db',addr:'127.0.0.1',ver:'170011'}]);
 await assert.rejects(c({...conf,ssl:{rejectUnauthorized:true},application_name:'r37c_untrusted_ca'}));
 // Pin stop observed after the write: fail final verification and rollback the actual TX.
 const stopped=await begin('r37c_mgmt_stopped');let reads=0;
 const ps=bindManagementStorage(stopped.query.bind(stopped),async()=>({...x.context,pin:{...x.context.pin,enabled:++reads===1}}));
 await ps.lockLifecycle();assert.equal(await ps.apply(x.kind,x.envelope),x.v.evidence_sha256);await assert.rejects(ps.assertReady());assert.equal((await stopped.query('ROLLBACK')).command,'ROLLBACK');
 assert.equal((await ctrl.query('SELECT count(*)::int AS n FROM persona_r37c_management.management_evidence WHERE approval_id=$1',[x.v.body.approval_id])).rows[0].n,0);
 console.log('R37C_MANAGEMENT_TLS_STOP_ROLLBACK=PASS');
 const a=await begin('r37c_mgmt_a'),b=await begin('r37c_mgmt_b'),pa=bind(a),pb=bind(b);
 await pa.lockLifecycle();assert.equal(await pa.apply(x.kind,x.envelope),x.v.evidence_sha256);
 const waiting=pb.lockLifecycle();let blocked=false;for(let i=0;i<80;i++){const r=await ctrl.query("SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE application_name='r37c_mgmt_b' AND wait_event_type='Lock' AND wait_event='advisory') AS v");if(r.rows[0].v){blocked=true;break}await new Promise(r=>setTimeout(r,100))};assert(blocked);
 await pa.assertReady();assert.equal((await a.query('COMMIT')).command,'COMMIT');await waiting;await assert.rejects(pb.apply(x.kind,x.envelope));assert.equal((await b.query('ROLLBACK')).command,'ROLLBACK');
 assert.equal((await ctrl.query('SELECT count(*)::int AS n FROM persona_r37c_management.management_evidence WHERE approval_id=$1',[x.v.body.approval_id])).rows[0].n,1);
 console.log('R37C_MANAGEMENT_TLS_CONCURRENT=PASS');
 // Cross-connection guard is before the write, not just before the returned value.
 const y=fixture().g,one=await begin('r37c_mgmt_guard_a'),two=await begin('r37c_mgmt_guard_b');let n=0;
 const port2=bindManagementStorage((q,p)=>(++n===1?one:two).query(q,p),async()=>y.context);
 await port2.lockLifecycle();await assert.rejects(port2.apply(y.kind,y.envelope));await one.query('ROLLBACK');await two.query('ROLLBACK');assert.equal((await ctrl.query('SELECT count(*)::int AS n FROM persona_r37c_management.management_evidence WHERE approval_id=$1',[y.v.body.approval_id])).rows[0].n,0);
 console.log('R37C_MANAGEMENT_TLS_TX_GUARD=PASS');
}finally{await Promise.allSettled(clients.map(x=>x.end()));}
