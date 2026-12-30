import {test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID,createHash,generateKeyPairSync,sign} from 'node:crypto';
import {fingerprint} from '../growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {operationBytes,nextStages} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
import {paths,readPreview,readResult} from '../growth-applied-delivery-package-e-stage-http-v2/wire.mjs';
const origin='https://fixture.example.invalid',deployment='r37e-test',now=1800000000,h=x=>createHash('sha256').update(x).digest('hex');
const kp=generateKeyPairSync('ed25519'),ga=generateKeyPairSync('ed25519');
const signed=(kind,b,key)=>({body:b,signature:sign(null,operationBytes(kind,b),key.privateKey).toString('base64url')});
const party=key=>({binding_id:randomUUID(),civilization_id:'C-'+randomUUID(),persona_user_id:randomUUID(),appointment_id:randomUUID(),operation_key_sha256:fingerprint(key.publicKey),civilization_session_id:randomUUID(),persona_session_id:randomUUID()});
const pref=(n,x)=>Object.fromEntries(Object.entries(x).map(([k,v])=>[n+'_'+k,v]));
const cred=n=>({persona_access_token:'fixture-token-'+n,civilization_session_ref:'fixture-session-'+n});
const result=(status='COMMITTED_ACK_HOLD')=>({status,recorded_at:status==='COMMITTED_ACK_HOLD'?now:null,commit_acknowledged:status==='COMMITTED_ACK_HOLD',execution_authorized:false,retry_allowed:false,release:false});
import {createPrivateStageBoundary} from './e-boundary.mjs';
function setup({recovery=false}={}){
 const stage=recovery?'attest_intent':'consume_intent',state=recovery?'intent_committed_unsigned_hold':'no_intent_observed_hold',a=party(kp),authorizer=party(ga);
 const target={deployment,intent_id:randomUUID(),approval_id:randomUUID(),decision_id:randomUUID(),review_id:randomUUID(),round_id:randomUUID(),world:'business',event_id:randomUUID(),wire_sha256:h('wire'),utc_day:'2026-12-19',source_position:1,approval_signed_sha256:h('approval'),review_receipt_sha256:h('review'),seal_validation_sha256:h('seal'),source_observation_sha256:h('source'),receiver_observation_sha256:h('receiver'),stage,observed_state:state,prior_row_sha256:recovery?h('row'):null,prior_signed_sha256:null,reobservation_sha256:h('reobs')};
 let g=null;const common={operation_id:randomUUID(),signing_key_sha256:a.operation_key_sha256,...target,...pref('actor',a),issued_at:now-1,expires_at:now+60};
 if(recovery){const {civilization_session_id,persona_session_id,...ex}=a;g=signed('grant',{version:'persona-applied-delivery-recovery-grant-v1',grant_id:randomUUID(),signing_key_sha256:authorizer.operation_key_sha256,...target,...pref('actor',authorizer),...pref('executor',ex),issued_at:now-2,expires_at:now+70},ga);}
 const op=signed(recovery?'execute':'normal',{version:recovery?'persona-applied-delivery-recovery-operation-v1':'persona-applied-delivery-consume-operation-v1',...common,...(recovery?{grant_id:g.body.grant_id,grant_signed_sha256:h(Buffer.concat([operationBytes('grant',g.body),Buffer.from(g.signature,'base64url')]))}:{})},kp);
 const data={request:{operation:op,grant:g,observation_pair:{marker:'fixture'},observed_at:now-2,attestation:null,credentials:recovery?{recovery_authorizer:cred('grant'),recovery_executor:cred('exec')}:{consumer:cred('consumer')}},prior_operation_id:null};
 const actor={...a,role:recovery?'applied_delivery_recovery_executor':'applied_delivery_consumer',expires_at:now+100};
 let t=now;const calls={auth:0,load:0,claim:0,execute:0,preflight:0},store=new Map(),hooks={};
 const make=()=>createPrivateStageBoundary({origin,deployment,clock:()=>t,authenticate:async r=>{calls.auth++;return hooks.auth?hooks.auth(actor,r,calls.auth):actor;},loadPrepared:async(a,id)=>{calls.load++;assert.equal(id,common.operation_id);return hooks.load?hooks.load(data,a,calls.load):data;},claim:async v=>{calls.claim++;assert.deepEqual(Object.keys(v).sort(),['actor_sha256','deployment','expires_at','operation_id','preview_sha256']);assert(!JSON.stringify(v).includes('fixture-token'));if(hooks.claim)return hooks.claim(v,store);if(store.has(v.operation_id))return false;store.set(v.operation_id,v);return true;},stageExecutor:{preflight:async q=>{calls.preflight++;assert.equal(q.operation.body.operation_id,common.operation_id);assert(Object.isFrozen(q));return hooks.preflight?hooks.preflight(q,calls.preflight):true;},execute:async(q,p)=>{calls.execute++;assert.equal(q.operation.body.operation_id,common.operation_id);return hooks.execute?hooks.execute(q,p):result();}}});
 const req=(path,body,handler=make())=>handler(new Request(origin+path,{method:'POST',headers:{origin,'content-type':'application/json','x-r37-intent':'stage-v1','sec-fetch-site':'same-origin'},body:JSON.stringify(body)}));
 const id=common.operation_id,preview=async()=>{const r=await req(paths.preview,{operation_id:id});assert.equal(r.status,200);return r.json();},submit=p=>req(paths.submit,{operation_id:id,preview_sha256:p.preview_sha256});
 return {data,actor,calls,id,store,hooks,preview,submit,setTime:x=>{t=x;}};
}
test('preview independently preflights without spending a claim',async()=>{const s=setup();await s.preview();assert.equal(s.calls.preflight,1);assert.equal(s.calls.claim,0);assert.equal(s.calls.execute,0);});
for(const recovery of [false,true])test('successful signed fixture through fixed composition '+recovery,async()=>{const s=setup({recovery}),p=await s.preview(),r=await s.submit(p);assert.equal((await r.json()).state,'recorded_ack');assert.equal(s.calls.preflight,4);assert.equal(s.calls.claim,1);assert.equal(s.calls.execute,1);});
for(const when of [1,2,3,4])test('preflight denial at read '+when,async()=>{const s=setup();s.hooks.preflight=(q,n)=>n!==when;if(when===1){await assert.rejects(s.preview());}else{const p=await s.preview(),r=await s.submit(p);assert.equal(r.status,when===2?403:200);if(when>=3)assert.equal((await r.json()).state,'unknown');}assert.equal(s.calls.execute,0);assert.equal(s.store.size,when===4?1:0);});
for(const bad of [null,1,{},'true'])test('strict preflight result '+JSON.stringify(bad),async()=>{const s=setup();s.hooks.preflight=()=>bad;await assert.rejects(s.preview());assert.equal(s.calls.claim,0);});
test('preflight exception before claim',async()=>{const s=setup(),p=await s.preview();s.hooks.preflight=(q,n)=>{if(n===3)throw Error('lost');return true};assert.equal((await (await s.submit(p)).json()).state,'unknown');assert.equal(s.store.size,0);assert.equal(s.calls.execute,0);});
test('expiry while awaiting preflight',async()=>{const s=setup();s.hooks.preflight=()=>{s.setTime(now+60);return true};await assert.rejects(s.preview());assert.equal(s.calls.claim,0);});
test('changed proof after display is never executed',async()=>{const s=setup(),p=await s.preview();s.hooks.load=d=>({...d,request:{...d.request,observation_pair:{marker:'changed'}}});assert.equal((await s.submit(p)).status,409);assert.equal(s.calls.claim,0);assert.equal(s.calls.execute,0);});
test('preflight success cannot override duplicate claim',async()=>{const s=setup(),p=await s.preview();await s.submit(p);assert.equal((await s.submit(p)).status,403);assert.equal(s.calls.execute,1);});
