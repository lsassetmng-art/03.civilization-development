// Disposable test process only; not installed or invoked by production code.
import net from 'node:net';
import {listenStagePort,createStagePortClient} from './stage-ipc.mjs';
import {unknown,encode,request,MAX_REQUEST} from './ipc-protocol.mjs';
const [mode,path,kind]=process.argv.slice(2);const endpoint={path,uid:31401,gid:31401,clientUid:31402,clientGid:31402};
const packet={operation:{body:{operation_id:'12345678-1234-1234-1234-123456789012'},signature:'fixture'},grant:null,observation_pair:{},observed_at:1,attestation:null,credentials:{consumer:{persona_access_token:'fixture',civilization_session_ref:'fixture-ref'}}};
const committed={status:'COMMITTED_ACK_HOLD',recorded_at:1,commit_acknowledged:true,execution_authorized:false,retry_allowed:false,release:false};
if(mode==='server'){
 process.umask(0o077);let count=0;const port=await listenStagePort(endpoint,{async preflight(){console.log('PREFLIGHT');return true},async execute(){console.log('EXECUTE='+ ++count);if(kind==='slow')await new Promise(r=>setTimeout(r,1000));return committed}});console.log('READY');process.once('SIGTERM',async()=>{await port.close();console.log('CLOSED');process.exit(0)});
}else if(mode==='client'){
 const p=createStagePortClient(endpoint);if(kind==='sequence'){for(let i=0;i<20;i++){if(await p.preflight(packet)!==true)throw Error('SEQUENCE_FAILED');}console.log('SEQUENCE=PASS');process.exit(0)}const r=kind==='preflight'?await p.preflight(packet):await p.execute(packet,null);console.log(JSON.stringify(r));
}else if(mode==='raw'){
 const s=net.createConnection({path,allowHalfOpen:true});let received='';s.on('data',b=>received+=b);s.on('end',()=>s.destroy());s.on('error',e=>{console.log('ERROR='+e.code)});s.on('close',()=>{console.log('RESULT='+received.trim())});s.once('connect',()=>{if(kind==='drop'){s.end(encode(request('execute',packet),MAX_REQUEST));setTimeout(()=>s.destroy(),100)}else if(kind==='trailing'){s.end(Buffer.from(JSON.stringify(request('execute',packet))+'\n{}\n'))}else if(kind==='partial'){s.end(Buffer.from('{'))}else s.end(encode(request('execute',packet),MAX_REQUEST))});
}
