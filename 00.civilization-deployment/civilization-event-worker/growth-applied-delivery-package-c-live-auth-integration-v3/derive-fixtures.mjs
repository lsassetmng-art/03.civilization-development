import assert from 'node:assert/strict';import {readFileSync,writeFileSync} from 'node:fs';import {createHash} from 'node:crypto';
const sha=x=>createHash('sha256').update(x).digest('hex');const prev='growth-applied-delivery-package-c-live-auth-integration-v2',next='growth-applied-delivery-package-c-live-auth-integration-v3';
const read=(n,h)=>{const x=readFileSync(new URL('../'+prev+'/'+n,import.meta.url),'utf8');assert.equal(sha(x),h);return x};const one=(s,a,b)=>{assert.equal(s.split(a).length,2,a.slice(0,200));return s.replace(a,()=>b)};
let js=read('live-fixture.mjs','6be17907dc79ba3b0089f06636d5f9c3a02138950057411f259a3bb7441f32b6');
js=one(js,"import {runLiveStages} from './live-stages.mjs';","import {runLiveStages} from './live-stages.mjs';\nimport {assertFreshStopProbe,exactDenial} from './stop-probe.mjs';");
// Reuse the existing builder with explicitly scoped fresh fixture inputs, never re-sign old reservations.
js=one(js,'async function unusedCommand(){let denied;','async function unusedCommand(ss0=ss,state0=state,v0=v){const ss=ss0,state=state0,v=v0;let denied;');
// Default initializers cannot refer to shadowed locals (TDZ); use an outer default context instead.
js=one(js,'async function unusedCommand(ss0=ss,state0=state,v0=v){const ss=ss0,state=state0,v=v0;let denied;','async function unusedCommand({scenario,context,verifier}={scenario:ss,context:state,verifier:v}){let denied;');
const start=js.indexOf('async function unusedCommand('),end=js.indexOf('\n const authorizeUnused=',start);assert(start>0&&end>start);
let b=js.slice(start,end);b=b.replaceAll('state.a.','context.a.').replaceAll('state.selector','context.selector').replaceAll('state.r.p','context.r.p').replaceAll('state.consumer','context.consumer').replaceAll('ss.normalEnvelope','scenario.normalEnvelope').replaceAll('ss.stage','scenario.stage').replaceAll('ss.active','scenario.active').replaceAll('denied=v.normal','denied=verifier.normal');js=js.slice(0,start)+b+js.slice(end);
const a0=js.indexOf(' const authorizeUnused='),a1=js.indexOf('\n const reserveUnused=',a0);assert(a0>0&&a1>a0);let auth=js.slice(a0,a1);auth=one(auth,'authorizeUnused=cmd=>','authorizeUnused=(cmd,context=state)=>').replaceAll('state.a','context.a').replaceAll('state.selector','context.selector');js=js.slice(0,a0)+auth+js.slice(a1);
const cut=js.indexOf(' const change= randomUUID();const sr=await writer.stop('),tail=js.indexOf('\n }catch(e)',cut);assert(cut>0&&tail>cut);
js=js.slice(0,cut)+` // R2 failed because the old closure command expired during the authenticated recovery wait.
 // Reproduce its distinct expiry rejection while the pin is still active; never treat it as a stop test.
 phase='stop_expiry_reproduction';const dbEpoch=async()=>Number((await pc.query("SELECT floor(extract(epoch FROM clock_timestamp()))::bigint AS n")).rows[0].n);
 const oldExpiry=denied.proof.expires_at;assert((await dbEpoch())>=oldExpiry,'R37C_C_OLD_PROBE_NOT_EXPIRED');
 await pinRead();const expiredPort=await tx(pc,pOwner);try{await assert.rejects(expiredPort.write(denied),exactDenial('P0001','R37C_C_OPERATION_DENIED'));}finally{await clean(pc)}
 console.log('R37C_C_LIVE_STOP_EXPIRED_REPRO=PASS');
 // A separate fresh approval/operation/permit is prepared only after all long-running scenarios.
 // The same fresh probe must reach the write path before stop (rolled back), then be denied specifically by both gates.
 phase='stop_fresh_probe';const stopScenario=createScenario(f.deployment,now()),stopState=await seed(stopScenario),stopVerifier=createStorageCommandVerifier(stopScenario.cfg),stopCmd=await unusedCommand({scenario:stopScenario,context:stopState,verifier:stopVerifier});
 await tx(pc,pOwner);const stopPrep=await reserve(stopCmd);const stopIssued=await issue(stopCmd,keysets.persona,authorizeUnused(stopCmd,stopState));assert.equal(stopIssued.status,'ISSUANCE_OBSERVED_HOLD',JSON.stringify(stopIssued));
 const stopId=stopPrep.request.selector.operation_id,stopObservation={...stopPrep.request,state:'committed',reserved_at:stopIssued.envelope.body.reserved_at},stopWrite=keysets.persona.ver.write(stopCmd,stopIssued.envelope,stopObservation,now());
 const fresh=async()=>assertFreshStopProbe(stopCmd,stopIssued.envelope,await dbEpoch());
 const absent=async()=>{const pp=await tx(pc,pOwner);try{assert.equal((await pp.read('intent',stopState.selector)).state,'absent');const fp=await bindFenceOwnerTransaction(pc,'persona');assert.equal(keysets.persona.ver.observeAttempt(await fp.readAttempt(stopId),stopId,now()).state,'absent');}finally{await clean(pc)}};
 await fresh();await tx(pc,pOwner);try{const fp=await bindFenceOwnerTransaction(pc,'persona');const result=await fp.write(stopWrite);assert.equal(result.operation_id,stopId);assert.equal(result.commit_confirmed,false);}finally{await clean(pc)}
 await absent();console.log('R37C_C_LIVE_STOP_FRESH_PROBE_ROLLBACK=PASS');
 phase='stop_exact_fence';await fresh();const change=randomUUID(),sr=await writer.stop({deployment:f.deployment,priorRevision:1,manifestSha256:pin,changeRef:change});assert.equal(sr.status,'COMMITTED');await fenceChange(false,change);
 await tx(pc,pOwner);await tx(cc,cOwner);const observations=[];for(const o of ['persona','civilization']){const k=keysets[o],port=await bindFenceOwnerTransaction(dbOf(o),o);observations.push(k.ver.observeFence(await port.readFence(f.deployment),now()))}assert.equal(classifyStopFences({deployment:f.deployment,revision:2,manifest_sha256:pin,change_ref:change},...observations).status,'STOP_FENCES_OBSERVED_HOLD');
 try{await fresh();await assert.rejects((await bindFenceOwnerTransaction(pc,'persona')).write(stopWrite),exactDenial('P0001','R37C_C_PERMIT_STALE_FENCE'));}finally{await clean(pc);await clean(cc)}
 console.log('R37C_C_FENCED_STOP_BOTH=PASS');console.log('R37C_C_LIVE_STOP_EXACT_FENCE_DENIED=PASS');
 phase='stop_exact_raw';const p=await tx(pc,pOwner);try{await fresh();await assert.rejects(p.write(stopCmd),exactDenial('42501','R37C_A_STOPPED_OR_STALE'));}finally{await clean(pc)}console.log('R37C_C_STOP_DENIED=PASS');
 await absent();console.log('R37C_C_LIVE_STOP_NO_WRITE=PASS');`+js.slice(tail);
let shell=read('run-live-fixture.sh','43b2b2213d671480c38cf6739ab56fa9c7fe1956383ddfec5f38b49f668a80fc');shell=one(shell,prev,next);
const marks=['R37C_C_LIVE_STOP_EXPIRED_REPRO=PASS','R37C_C_LIVE_STOP_FRESH_PROBE_ROLLBACK=PASS','R37C_C_LIVE_STOP_EXACT_FENCE_DENIED=PASS','R37C_C_LIVE_STOP_NO_WRITE=PASS'];
shell=one(shell,'R37C_C_LIVE_AUTH_B_HISTORY_UNCHANGED=PASS; do','R37C_C_LIVE_AUTH_B_HISTORY_UNCHANGED=PASS '+marks.join(' ')+'; do');
for(const [table,oldCount,newCount] of [['persona_applied_delivery_admin.applied_delivery_approval_v1',5,6],['persona_r37c_delivery.global_reservation_v1',28,29],['persona_r37c_delivery.global_authority_claim_v1',38,39],['persona_r37c_delivery.permit_issue_claim_v1',28,29],['persona_r37c_delivery.permit_issue_record_v1',27,28]])shell=one(shell,`count(*) FROM ${table})=${oldCount}`,`count(*) FROM ${table})=${newCount}`);
let rs=read('run-live-recovery.sh','70cdc7dde9c9718868413d39ac2a3a011b8ca85b36ac87a97f44f73cf2b57530');rs=one(rs,prev,next);
const rj=read('live-recovery-fixture.mjs','2fdb7a5eb0f71f40a97a511bac82b6efab55f6f85c34bb6a90c0cdea910fbc37');
for(const [name,value] of [['live-fixture.mjs',js],['run-live-fixture.sh',shell],['run-live-recovery.sh',rs],['live-recovery-fixture.mjs',rj]]){const f=new URL(name,import.meta.url);if(process.argv.includes('--check'))assert.equal(readFileSync(f,'utf8'),value);else writeFileSync(f,value)}
