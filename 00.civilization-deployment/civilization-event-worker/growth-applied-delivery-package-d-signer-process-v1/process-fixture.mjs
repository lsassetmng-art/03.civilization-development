// Test only: separate process using synthetic DB results. Never loaded by main.mjs.
import {readFileSync,writeFileSync} from 'node:fs';
import net from 'node:net';
import assert from 'node:assert/strict';
import {startSignerService} from './service.mjs';
import {createIsolatedSigningPort} from './issuer-adapter.mjs';
const [mode,...args]=process.argv.slice(2);
if(mode==='server'){
 const [config,fixturePath,ledger]=args;const {body,q}=JSON.parse(readFileSync(fixturePath));let serial=0,committed=false,admissionId;
 class Client{constructor(c){this.n=++serial;assert(c.ssl.rejectUnauthorized);assert.equal(c.application_name,'r37d_signer_'+body.destination)}on(){}async connect(){}async end(){}async query(sql,a=[]){
 if(sql.includes('pg_stat_ssl')||sql.includes('pg_auth_members'))return {rows:[{value:true}]};
 if(sql.includes('pg_backend_pid() AS pid'))return {rows:[{pid:this.n,xid:String(this.n),ok:true}]};
 if(sql.includes('signer_admit_v1')){assert.equal(a[0],q.operation_id);assert.equal(a[1],q.canonical_sha256);writeFileSync(ledger,'synthetic admission\n',{flag:'wx',mode:0o600});admissionId=a[2];return {rows:[{value:{state:'pending',admission_id:admissionId,operation_id:q.operation_id,canonical_sha256:q.canonical_sha256,body}}]}}
 if(sql.includes('signer_observe_v1')){assert(committed);assert.equal(a[2],admissionId);return {rows:[{value:{state:'committed',admission_id:admissionId,operation_id:q.operation_id,canonical_sha256:q.canonical_sha256,body}}]}}
 if(sql==='COMMIT'){committed=true;return {command:'COMMIT'}}return {command:sql.startsWith('BEGIN')?'BEGIN':sql==='ROLLBACK'?'ROLLBACK':'SET'};
 }}
 try{const svc=await startSignerService({configPath:config,Client});process.once('SIGTERM',async()=>{await svc.close()});console.log('READY')}catch{console.error('HOLD');process.exitCode=2}
}else if(mode==='client'){
 try{const {trustedConfig,endpoint,raw}=JSON.parse(readFileSync(args[0]));const sig=await createIsolatedSigningPort({trustedConfig,endpoint})(Buffer.from(raw,'base64'));console.log(sig)}catch{console.error('HOLD');process.exitCode=2}
}else if(mode==='read'){
 try{readFileSync(args[0]);console.error('UNEXPECTED_READ');process.exitCode=3}catch(e){assert.equal(e.code,'EACCES');console.log('READ_DENIED')}
 }else if(mode==='compose'){
 try{const {createIsolatedStageRuntime}=await import('./runtime-isolated.mjs');const config=JSON.parse(readFileSync(args[0]));class Client{constructor(){throw Error('DB_MUST_NOT_OPEN_DURING_COMPOSITION')}};const runtime=createIsolatedStageRuntime({...config,Client,clock:()=>Math.floor(Date.now()/1000)});assert.equal(typeof runtime.execute,'function');console.log('COMPOSED')}catch(e){if(e.code==='ERR_MODULE_NOT_FOUND'){console.error('MISSING_TEST_DEPENDENCY');process.exitCode=3}else{console.log('COMPOSE_HOLD');process.exitCode=2}}
}else if(mode==='socket-denied'){
 const s=net.createConnection({path:args[0]});s.on('connect',()=>{s.destroy();process.exitCode=3});s.on('error',e=>{assert.equal(e.code,'EACCES');console.log('KERNEL_SOCKET_DENIED')});
}else if(mode==='raw'){
 try{const [path,data]=args;const s=net.createConnection({path,allowHalfOpen:true});let response='';s.setTimeout(2000,()=>s.destroy());s.on('connect',()=>s.end(data));s.on('data',b=>response+=b.toString());s.on('error',()=>{});await new Promise(r=>s.on('close',r));assert.equal(response,'');console.log('DENIED')}catch{process.exitCode=3}
}else throw Error('test mode');
