// Integration fixture: real dedicated runtime and fixed SQL, synthetic signed historical evidence and local HTTPS Auth.
import assert from 'node:assert/strict';
import {randomUUID,sign} from 'node:crypto';
import {readFileSync} from 'node:fs';
import {setTimeout as delay} from 'node:timers/promises';
import {createLiveScenario} from './live-scenario.mjs';
import {createDedicatedStageRuntime} from '../growth-applied-delivery-package-c-dedicated-transport-v1/runtime.mjs';
import {createDedicatedTransport} from '../growth-applied-delivery-package-c-dedicated-transport-v1/transport.mjs';
import {createRecoveryReader,createRecoveryReconciler} from '../growth-applied-delivery-package-c-recovery-reader-v1/recovery-reader.mjs';
import {operationBytes} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
import {sha256} from '../growth-applied-delivery-sealed-contract-v1/sealed-observation.mjs';
const now=()=>Math.floor(Date.now()/1000);
const pick=(o,ks)=>Object.fromEntries(ks.map(k=>[k,o[k]]));
export async function runLiveStages({work,port,f,pin,actors,seed,configs,keysets,Client}){
 const ca=configs.issuer.ca,rs=Object.fromEntries(['persona','civilization'].map(k=>[k,{host:'127.0.0.1',port,database:k==='persona'?configs.issuer.database:configs.peer.database,user:k==='persona'?'r37c_c_fixture_p_read':'r37c_c_fixture_c_read',password:readFileSync(work+'/c-recovery-'+k+'-password','utf8').trim(),ca}]));
 const transport=createDedicatedTransport({configs,Client}),readers=Object.fromEntries(Object.entries(rs).map(([k,config])=>[k,createRecoveryReader(k,{config,Client})])),reconcile=createRecoveryReconciler(readers);
 const destinations=Object.fromEntries(Object.entries(keysets).map(([k,x])=>[k,x.cfg])),signers=Object.fromEntries(Object.entries(keysets).map(([k,x])=>[k,bytes=>sign(null,bytes,x.permit.privateKey).toString('base64url')]));
 const initialVerified=actors.verified();let phase='setup';const intents=[];
 try{for(const recovery of [false,true]){const s=createLiveScenario(f.deployment,now(),recovery?20:80,actors.subjects),state=await seed(s),selector=state.selector;intents.push(selector.intent_id);const runtime=createDedicatedStageRuntime({commandConfig:s.cfg,manifestSha256:pin,authConfig:actors.authConfig,configs,recoveryConfigs:rs,destinations,signers,Client});
 const inspect=async()=>{const r=await transport.runIssue('persona',async p=>{assert.equal(await p.authority.persona.requirePin(f.deployment,pin),true);const original=await p.authority.persona.readApproval(state.a.approval_id),reads={intent:await p.authority.persona.read('intent',selector),source:await p.authority.civilization.read('source',selector),completion:await p.authority.persona.read('completion',selector)};return {original,reads,history:reads.intent.state==='absent'?null:await p.authority.persona.readInitialHistory(selector.intent_id)}});assert.equal(r.status,'COMMITTED');return r.value};
 for(let n=0;n<6;n++){phase=(recovery?'recovery_':'normal_')+s.stages[n];if(recovery&&n===1){while(now()<=state.r.approval.body.expires_at)await delay(250)}const {original,reads,history}=await inspect(),at=now(),rMode=recovery&&n>0,kind=s.kinds[Math.floor(n/2)],observation_pair=s.pair(state.r.f,{issued_at:at-1,expires_at:at+90},{issued_at:at-1,expires_at:at+90}),input={selector,reads,storedReview:original.storedReview,storedApproval:original.storedApproval,approval_recorded_at:original.approval_recorded_at,observation_pair,observed_at:at,consumer:rMode?s.noSession(state.consumer):state.consumer,history,recovery_authorizer:rMode?state.authorizer:null,recovery_executor:rMode?state.executor:null};
 const expected=rMode?s.stage.expectedRecovery(input,at):s.stage.expectedNormal(input,at);assert.equal(expected.target.stage,s.stages[n]);const attestation=n%2?s.signForStorage(kind,reads[kind].row):null;
 let operation,grant,credentials;if(rMode){const {g,op}=s.recoveryEnvelopes(expected,at);operation=op;grant=g;credentials={recovery_authorizer:actors.credentials('recovery_authorizer'),recovery_executor:actors.credentials('recovery_executor')}}else{operation=s.normalEnvelope(expected,at);grant=null;credentials={consumer:actors.credentials('consumer')}}
 const request={operation,grant,observation_pair,observed_at:at,attestation,credentials};
 const digest=(kind,e)=>sha256(Buffer.concat([operationBytes(kind,e.body),Buffer.from(e.signature,'base64url')])),receiptSelector={...selector,stage:s.stages[n],operation_id:operation.body.operation_id,operation_sha256:digest(rMode?'execute':'normal',operation),grant_id:grant?.body.grant_id??null,grant_sha256:grant?digest('grant',grant):null};
 if(!recovery&&n===0){for(const cred of [actors.credentials('consumer','aal1'),actors.credentials('recovery_executor'),{...credentials.consumer,civilization_session_ref:randomUUID()}]){const result=await runtime.execute({...request,credentials:{consumer:cred}});assert(['DENIED_OR_NOT_STARTED_HOLD','RESERVATION_ROLLED_BACK_HOLD'].includes(result.status),JSON.stringify(result));assert.equal(result.retry_allowed,false);assert.equal((await reconcile.inspect(receiptSelector)).status,'NOT_OBSERVED_HOLD')}console.log('R37C_C_LIVE_AUTH_POSITIVE_PATH_NEGATIVE=PASS')}
 const result=await runtime.execute(request);assert.equal(result.status,'COMMITTED_ACK_HOLD',phase+' '+JSON.stringify(result));assert.equal(result.commit_acknowledged,true);assert.equal(result.retry_allowed,false);assert.equal(result.release,false);assert.equal(result.execution_authorized,false);const r=await reconcile.inspect(receiptSelector);assert.equal(r.status,'COMMITTED_OBSERVED_HOLD');assert.equal(r.recorded_at,result.recorded_at);const after=await inspect();assert.equal(after.reads[kind].state,n%2?'committed_signed':'committed_unsigned');if(n%2)assert.deepEqual(after.reads[kind].envelope,attestation);
 }
 const final=await inspect();for(const k of s.kinds)assert.equal(final.reads[k].state,'committed_signed');console.log(recovery?'R37C_C_LIVE_AUTH_RECOVERY_SIX_STAGES=PASS':'R37C_C_LIVE_AUTH_NORMAL_SIX_STAGES=PASS');
 }
 assert(actors.verified()>initialVerified+12);console.log('R37C_C_LIVE_AUTH_HTTPS_CALLS=PASS');return intents;
 }catch(e){console.error('R37C_C_LIVE_STAGE_PHASE='+phase+'|'+(e.code??'LOCAL'));throw e}
}
