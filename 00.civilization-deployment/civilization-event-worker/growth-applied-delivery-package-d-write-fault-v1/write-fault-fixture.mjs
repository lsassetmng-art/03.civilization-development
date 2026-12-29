// Linux real IPC test only: frozen R3 role IPC + coordinator, synthetic DB responses.
import assert from 'node:assert/strict';
import {appendFileSync,writeFileSync,existsSync} from 'node:fs';
import {setTimeout as delay} from 'node:timers/promises';
import {listenRole,createRoleClient} from './role-ipc.mjs';
import {composeRoleTransport} from './coordinator.mjs';
import {request,proof,writeInput,receipt,reservation,ledger,dispatch} from './write-fault-data.mjs';
const [mode,raw]=process.argv.slice(2),c=JSON.parse(raw);
if(mode==='worker'){
 const log=x=>appendFileSync(c.events,x+'\n');
 const s=await listenRole({role:c.role,endpoint:c.endpoint,open:async()=>{
  log('BEGIN');let done=false,written=false;return {
   async lock(){log('LOCK');return true},
   reservation:{async read(q){assert.deepEqual(q,request);log('RESERVATION');return c.fault==='wrong-reservation'?{...reservation,command_sha256:'d'.repeat(64)}:reservation}},
   ledger:{async read(id){assert.equal(id,request.selector.operation_id);log('ISSUE');return c.fault==='wrong-issue'?{...ledger,state:'claimed'}:ledger},async readDispatch(id){assert.equal(id,request.selector.operation_id);log('DISPATCH');return c.fault==='wrong-dispatch'?{...dispatch,signed_sha256:'e'.repeat(64)}:dispatch}},
   async write(x,d){assert.deepEqual(x,writeInput);assert.equal(d,proof.signed_sha256);assert(!written);log('WRITE');written=true;if(c.fault==='write-denied')throw Error('TEST_WRITE_DENIED');return receipt},
   async check(){log('CHECK');if(c.fault==='check-kill')process.exit(88);if(c.fault==='check-denied')throw Error('TEST_DENIED');return true},
   async finish(cmd){assert(!done);log(cmd+'_REQUEST');if(cmd==='COMMIT'){assert(written);if(c.fault==='request-loss')throw Error('TEST_REQUEST_LOSS');done=true;if(c.fault==='commit-rollback'){log('ROLLBACK');return 'ROLLBACK'}log('COMMIT');if(c.fault==='response-loss')throw Error('TEST_RESPONSE_LOSS');return 'COMMIT'}done=true;log('ROLLBACK');return 'ROLLBACK'},
   async rollback(){if(!done){log('ROLLBACK');done=true}},async close(){log('CLOSE')}
  };
 }});process.once('SIGTERM',async()=>{await s.close();process.exit(0)});console.log('READY');
}else if(mode==='coordinator'){
 const transport=composeRoleTransport(async k=>{const port=await createRoleClient(k,c.endpoints[k])();if(k!==c.barrierRole)return port;return Object.freeze({...port,async check(){const ok=await port.check();writeFileSync(c.ready,'CHECK_ACK\n',{flag:'wx'});for(let i=0;i<500&&!existsSync(c.go);i++)await delay(10);if(!existsSync(c.go))throw Error('TEST_BARRIER_TIMEOUT');return ok}})});
 const result=await transport.runWrite(c.destination,async ports=>ports.destination.write(writeInput));console.log(JSON.stringify(result));
}else throw Error('TEST_MODE');
