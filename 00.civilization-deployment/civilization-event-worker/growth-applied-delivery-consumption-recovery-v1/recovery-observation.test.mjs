import {test} from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,randomUUID,sign} from 'node:crypto';
import {fingerprint} from '../growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {consumptionBytes,chainKeys} from '../growth-applied-delivery-sealed-contract-v1/consumption-chain.mjs';
import {sha256} from '../growth-applied-delivery-sealed-contract-v1/sealed-observation.mjs';
import {createRecoveryObservationContract} from './recovery-observation.mjs';
const keys=Array.from({length:7},()=>generateKeyPairSync('ed25519')),names=['reviewPublicKey','approvalPublicKey','sourceObservationPublicKey','receiverObservationPublicKey','receiptPublicKey','intentPublicKey','completionPublicKey'];
const cfg={deployment:'r37c-test',...Object.fromEntries(names.map((n,i)=>[n,keys[i].publicKey]))},v=createRecoveryObservationContract(cfg),now=1800000000,h=c=>c.repeat(64);
const versions={intent:'persona-applied-delivery-consumption-intent-v1',source:'civilization-applied-delivery-source-receipt-v1',completion:'persona-applied-delivery-completion-v1'},keyIds={intent:5,source:4,completion:6};
function fixture(){const target={deployment:cfg.deployment,intent_id:randomUUID(),world:'business',event_id:randomUUID(),wire_sha256:h('a')};const common={...target,approval_id:randomUUID(),decision_id:randomUUID(),review_id:randomUUID(),round_id:randomUUID(),utc_day:'2026-12-19',source_position:1,approval_signed_sha256:h('b'),review_receipt_sha256:h('c'),seal_validation_sha256:h('d'),source_observation_sha256:h('e'),receiver_observation_sha256:h('f')};
 const read=(kind,row,which=keyIds[kind])=>{const body={version:versions[kind],signing_key_sha256:fingerprint(keys[which].publicKey),...row},raw=consumptionBytes(kind,body),sig=sign(null,raw,keys[which].privateKey);return {selector:{...target},state:'committed_signed',row:{...row},envelope:{body,signature:sig.toString('base64url')}}};
 const digest=(kind,s)=>sha256(Buffer.concat([consumptionBytes(kind,s.envelope.body),Buffer.from(s.envelope.signature,'base64url')]));
 const intent=read('intent',{...common,recorded_at:now-2}),source=read('source',{...common,intent_signed_sha256:digest('intent',intent),recorded_at:now-1}),completion=read('completion',{...common,intent_signed_sha256:digest('intent',intent),source_receipt_signed_sha256:digest('source',source),recorded_at:now});
 const empty=(state='absent')=>({selector:{...target},state,row:null,envelope:null});const unsigned=s=>({...s,state:'committed_unsigned',envelope:null});return {target,reads:{intent,source,completion},read,empty,unsigned};}
function check(f,expected){const r=v.classify(f.target,f.reads,now);assert.equal(r.state,expected);assert.deepEqual(r.target,f.target);for(const k of ['terminal','clearance','dispatch_resume','day_close','execution_authorized'])assert.equal(r[k],false);assert(Object.isFrozen(r)&&Object.isFrozen(r.observed)&&Object.isFrozen(r.target));return r;}
function deny(fn){const f=fixture();fn(f);assert.throws(()=>v.classify(f.target,f.reads,now));}
test('three signed rows verified, no execution',()=>check(fixture(),'completion_evidence_observed_hold'));
test('all absent target bound',()=>{const f=fixture();f.reads={intent:f.empty(),source:f.empty(),completion:f.empty()};check(f,'no_intent_observed_hold');});
test('signed intent only',()=>{const f=fixture();f.reads.source=f.empty();f.reads.completion=f.empty();check(f,'intent_observed_hold');});
test('signed source only after intent',()=>{const f=fixture();f.reads.completion=f.empty();check(f,'source_receipt_observed_hold');});
for(const kind of Object.keys(versions)){test(`${kind} committed unsigned never absent`,()=>{const f=fixture(),ks=Object.keys(versions),i=ks.indexOf(kind);f.reads[kind]=f.unsigned(f.reads[kind]);for(const k of ks.slice(i+1))f.reads[k]=f.empty();assert.equal(check(f,`${kind}_committed_unsigned_hold`).observed[kind],'committed_unsigned');});test(`${kind} unknown prevents completion`,()=>{const f=fixture();f.reads[kind]=f.empty('unknown');check(f,'unknown_hold');});}
for(const k of ['deployment','intent_id','world','event_id','wire_sha256'])test(`request/row target substitution ${k}`,()=>deny(f=>{f.target[k]=k==='deployment'?'other':k==='world'?'game':k==='wire_sha256'?h('b'):randomUUID();}));
test('entire valid chain for different request denied',()=>deny(f=>{const other=fixture();f.reads=other.reads;}));
test('absent response also target bound',()=>deny(f=>{f.reads.completion=f.empty();f.reads.completion.selector.intent_id=randomUUID();}));
test('unknown response with row denied',()=>deny(f=>{f.reads.completion.state='unknown';}));
test('orphan signed source denied',()=>deny(f=>{f.reads.intent=f.empty();}));
test('orphan unsigned completion denied',()=>deny(f=>{f.reads.source=f.empty();f.reads.completion=f.unsigned(f.reads.completion);}));
test('successor after unsigned intent denied',()=>deny(f=>{f.reads.intent=f.unsigned(f.reads.intent);}));
test('committed row differs from signed bytes',()=>deny(f=>{f.reads.source.row.approval_signed_sha256=h('2');}));
test('unsigned row must refer to same approval',()=>deny(f=>{f.reads.completion=f.unsigned(f.reads.completion);f.reads.completion.row.approval_id=randomUUID();}));
test('unsigned wrong prior digest denied',()=>deny(f=>{f.reads.completion=f.unsigned(f.reads.completion);f.reads.completion.row.intent_signed_sha256=h('2');}));
test('unsigned timestamp inversion denied',()=>deny(f=>{f.reads.completion=f.unsigned(f.reads.completion);f.reads.completion.row.recorded_at=now-3;}));
test('future committed row denied',()=>deny(f=>{f.reads.completion=f.unsigned(f.reads.completion);f.reads.completion.row.recorded_at=now+1;}));
test('wrong valid signature key denied',()=>deny(f=>{f.reads.completion=f.read('completion',f.reads.completion.row,0);}));
test('tampered signature denied',()=>deny(f=>{f.reads.completion.envelope.signature=Buffer.alloc(64).toString('base64url');}));
test('extra field denied',()=>deny(f=>{f.reads.intent.row.extra=1;}));
test('getter never called',()=>{const f=fixture();let got=false;Object.defineProperty(f.reads.intent.row,'event_id',{enumerable:true,get(){got=true;return f.target.event_id;}});assert.throws(()=>v.classify(f.target,f.reads,now));assert.equal(got,false);});
test('proxy denied',()=>deny(f=>{f.reads.intent=new Proxy(f.reads.intent,{});}));
test('unsigned row with supplied envelope denied',()=>deny(f=>{f.reads.completion.state='committed_unsigned';}));
test('shared signing keys denied',()=>assert.throws(()=>createRecoveryObservationContract({...cfg,completionPublicKey:cfg.intentPublicKey})));
test('wrong clock denied',()=>{const f=fixture();assert.throws(()=>v.classify(f.target,f.reads,NaN));});
