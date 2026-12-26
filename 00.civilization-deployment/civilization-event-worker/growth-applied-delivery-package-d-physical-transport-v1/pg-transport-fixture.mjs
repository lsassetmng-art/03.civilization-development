// Disposable two-cluster transport probe. No domain writes or production credentials.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import {join} from 'node:path';
import {setTimeout as delay} from 'node:timers/promises';
import {randomUUID} from 'node:crypto';
import {openLoopbackFaultProxy} from './loopback-fault-proxy.mjs';
import {readPhysicalEvidence} from './cluster-evidence.mjs';
const [root,p,c,psql]=process.argv.slice(2);assert(root&&psql&&p!==c);
const specs=Object.fromEntries([['persona',p,'r37c_registry_fixture','p'],['civilization',c,'r37c_a_civ_fixture','c']].map(([side,port,database,k])=>[side,{port:Number(port),database,data_directory:join(root,k,'db'),socket_directory:join(root,k,'s')} ]));
const physical=readPhysicalEvidence({root,specs,psql});
if(process.env.R37D_MODE==='identity'){console.log(JSON.stringify(physical));}else{
 assert.equal(process.env.R37D_MODE,'probe');
 const {Client}= (await import('pg')).default;
 const sides=['persona','civilization'];
 const configs=Object.fromEntries(sides.map((side,i)=>{const k=i?'c':'p',s=specs[side];return [side,{host:'127.0.0.1',port:s.port,database:s.database,user:'r37d_'+k+'_writer',password:readFileSync(join(root,k,'writer-password'),'utf8').trim(),ssl:{ca:readFileSync(join(root,k,'db','server.crt')),rejectUnauthorized:true,servername:'localhost'},connectionTimeoutMillis:3000,query_timeout:5000}]}));
 async function connect(config){const cl=new Client(config);cl.on('error',()=>{});try{await cl.connect();return cl}catch(e){await cl.end().catch(()=>{});throw e}}
 async function reader(side){const k=side==='persona'?'p':'c';return connect({...configs[side],user:'r37d_'+k+'_reader',password:readFileSync(join(root,k,'reader-password'),'utf8').trim()})}
 async function observe(side,id){const cl=await reader(side);try{return (await cl.query('SELECT id::text, payload FROM r37d_probe.evidence WHERE id=$1',[id])).rows}finally{await cl.end()}}
 async function waitForRow(side,id){for(let n=0;n<30;n++){const r=await observe(side,id);if(r.length)return r;await delay(30)}throw Error('R37D_COMMITTED_ROW_NOT_OBSERVED')}
 async function waitForGone(side,pid){const cl=await reader(side);try{for(let n=0;n<40;n++){if(!(await cl.query('SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE pid=$1) AS present',[pid])).rows[0].present)return;await delay(50)}throw Error('R37D_BACKEND_NOT_GONE')}finally{await cl.end()}}
 for(const side of sides){const other=sides.find(x=>x!==side),cfg=configs[side];
  await assert.rejects(connect({...cfg,ssl:{...cfg.ssl,ca:configs[other].ssl.ca}}), e=>['DEPTH_ZERO_SELF_SIGNED_CERT','SELF_SIGNED_CERT_IN_CHAIN','UNABLE_TO_VERIFY_LEAF_SIGNATURE','UNABLE_TO_GET_ISSUER_CERT_LOCALLY'].includes(e.code));
  await assert.rejects(connect({...cfg,user:configs[other].user,password:configs[other].password}), e=>e.code==='28000'||e.code==='28P01');
  await assert.rejects(connect({...cfg,ssl:false}),e=>e.code==='28000');
  const wo=await connect(cfg);try{for(const sql of ['SELECT id FROM r37d_probe.evidence',`UPDATE r37d_probe.evidence SET payload='forbidden'`,'DELETE FROM r37d_probe.evidence'])await assert.rejects(wo.query(sql),e=>e.code==='42501')}finally{await wo.end()}
  const ro=await reader(side);try{await assert.rejects(ro.query('INSERT INTO r37d_probe.evidence VALUES($1,$2)',[randomUUID(),'forbidden']),e=>e.code==='42501')}finally{await ro.end()}
  for(const dir of ['toClient','toServer']){const id=randomUUID(),payload=side+'-'+dir;const proxy=await openLoopbackFaultProxy({targetPort:cfg.port,deadlineMs:12000});let cl,ack;
   try{cl=await connect({...cfg,port:proxy.port,query_timeout:15000});const pid=(await cl.query('SELECT pg_backend_pid() AS pid')).rows[0].pid;const witness=await reader(side);try{assert.equal((await witness.query('SELECT EXISTS(SELECT 1 FROM pg_stat_activity WHERE pid=$1) AS present',[pid])).rows[0].present,true)}finally{await witness.end()}await cl.query('BEGIN');await cl.query('INSERT INTO r37d_probe.evidence VALUES($1,$2)',[id,payload]);assert.deepEqual(await observe(side,id),[]);proxy.arm(dir);let settled=false;ack=cl.query('COMMIT').then(()=>{settled=true;return 'ACK'},()=>{settled=true;return 'ERROR'});const b=await proxy.waitForBlocked();assert(b.blockedBytes>0);
    if(dir==='toClient')assert.deepEqual(await waitForRow(side,id),[{id,payload}]);else assert.deepEqual(await observe(side,id),[]);
    assert.equal(settled,false,'ACK_BEFORE_CUT');proxy.cut();assert.equal(await ack,'ERROR');await cl.end().catch(()=>{});cl=null;await waitForGone(side,pid);
    assert.deepEqual(await observe(side,id),dir==='toClient'?[{id,payload}]:[]);assert.deepEqual(await observe(other,id),[]);
    if(dir==='toClient'){const duplicate=await connect(cfg);try{await assert.rejects(duplicate.query('INSERT INTO r37d_probe.evidence VALUES($1,$2)',[id,payload]),e=>e.code==='23505')}finally{await duplicate.end()}}
   }finally{await proxy.close();if(cl)await cl.end().catch(()=>{});if(ack)await ack}
  }
 }
 console.log('R37D_PHYSICAL_TLS_ACL=PASS');console.log('R37D_PG_COMMIT_RESPONSE_CUT_BOTH=PASS');console.log('R37D_PG_COMMIT_REQUEST_CUT_BOTH=PASS');console.log('R37D_PG_DUPLICATE_EVIDENCE_DENIED=PASS');
}
