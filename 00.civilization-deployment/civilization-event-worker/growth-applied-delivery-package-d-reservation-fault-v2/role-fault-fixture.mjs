// Test-only fault controller. Uses frozen R3 IPC and coordinator; no database client.
import {appendFileSync,writeFileSync,existsSync} from 'node:fs';
import {setTimeout as delay} from 'node:timers/promises';
import {listenRole,createRoleClient} from './role-ipc.mjs';
import {composeRoleTransport} from './coordinator.mjs';
const [mode,raw]=process.argv.slice(2),c=JSON.parse(raw);
if(mode==='worker'){
 const log=x=>appendFileSync(c.events,x+'\n');
 const s=await listenRole({role:c.role,endpoint:c.endpoint,open:async()=>{
  log('BEGIN');let done=false;return {
   async lock(){log('LOCK');return true},
   async check(){log('CHECK');if(c.fault==='check-kill')process.exit(88);if(c.fault==='check-denied')throw Error('TEST_DENIED');return true},
   async finish(cmd){if(done)throw Error('TEST_FINISHED');log(cmd+'_REQUEST');if(cmd==='COMMIT'){
    if(c.fault==='request-loss')throw Error('TEST_REQUEST_LOSS');
    if(c.fault==='commit-rollback'){done=true;log('ROLLBACK');return 'ROLLBACK'}
    done=true;log('COMMIT');if(c.fault==='response-loss')throw Error('TEST_RESPONSE_LOSS');return 'COMMIT';
   }done=true;log('ROLLBACK');return 'ROLLBACK'},
   async rollback(){if(!done){log('ROLLBACK');if(c.fault==='cleanup-loss')throw Error('TEST_CLEANUP_LOSS');done=true}},
   async close(){log('CLOSE')}
  };
 }});process.once('SIGTERM',async()=>{await s.close();process.exit(0)});console.log('READY');
}else if(mode==='coordinator'){
 const transport=composeRoleTransport(async k=>{const port=await createRoleClient(k,c.endpoints[k])();if(k!==c.barrierRole)return port;return Object.freeze({...port,async check(){const ok=await port.check();writeFileSync(c.ready,'CHECK_ACK\n',{flag:'wx'});for(let i=0;i<500&&!existsSync(c.go);i++)await delay(10);if(!existsSync(c.go))throw Error('TEST_BARRIER_TIMEOUT');return ok}})});
 const methods={issue:'runIssue',admission:'runAdmission',write:'runWrite'};
 const result=await transport[methods[c.kind]](c.destination,async()=>42);console.log(JSON.stringify(result));
}else throw Error('TEST_MODE');
