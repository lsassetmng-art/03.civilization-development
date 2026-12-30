// Isolated fixture only: operation keys and identities originate in A/B enrollment and appointment fixture. Historical review/approval and observation signatures remain synthetic.
import assert from 'node:assert/strict';
import {generateKeyPairSync,randomUUID,sign} from 'node:crypto';
import {fingerprint,reviewBytes,approvalBytes} from '../growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {version,sealKeys,sealedOwnerBytes,sha256,createSealedObservationVerifier} from '../growth-applied-delivery-sealed-contract-v1/sealed-observation.mjs';
import {createSealedRecordVerifier} from '../growth-applied-delivery-sealed-contract-v1/sealed-record.mjs';
import {createStageContract,committedRowDigest} from '../growth-applied-delivery-package-c-stage-contract-v1/stage-contract.mjs';
import {createConsumptionContract,consumptionBytes,chainKeys} from '../growth-applied-delivery-sealed-contract-v1/consumption-chain.mjs';
import {operationBytes} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
export function createLiveScenario(dep,start,lifetime,subjects){
const rolesForFixture=['consumer','recovery_authorizer','recovery_executor'];
assert(Array.isArray(subjects)&&subjects.length===3);
for(const [i,x] of subjects.entries()){
 assert.deepEqual(Object.keys(x).sort(),['key','party','role'].sort());assert.equal(x.role,rolesForFixture[i]);
 assert.equal(x.key.privateKey.type,'private');assert.equal(x.key.privateKey.asymmetricKeyType,'ed25519');assert.equal(fingerprint(x.key.publicKey),x.party.operation_key_sha256);
 assert.deepEqual(Object.keys(x.party).sort(),['binding_id','civilization_id','persona_user_id','appointment_id','operation_key_sha256','civilization_session_id','persona_session_id'].sort());
}
for(const field of Object.keys(subjects[0].party))assert.equal(new Set(subjects.map(x=>x.party[field])).size,3,field);
subjects=subjects.map(x=>({...x,party:Object.freeze({...x.party})}));
const keys=Array.from({length:5},()=>generateKeyPairSync('ed25519')), config={deployment:dep,reviewPublicKey:keys[0].publicKey,approvalPublicKey:keys[1].publicKey,sourceObservationPublicKey:keys[2].publicKey,receiverObservationPublicKey:keys[3].publicKey,receiptPublicKey:keys[4].publicKey};
const v=createSealedObservationVerifier(config),rec=createSealedRecordVerifier(config),h=x=>x.repeat(64),b=x=>Buffer.from(JSON.stringify(x)).toString('base64'),dig=x=>sha256(Buffer.from(x,'base64')),now=start,flags={terminal:false,clearance:false,dispatch_resume:false,day_close:false};
function fixture(){const sel={world:'business',event_id:randomUUID(),wire_sha256:h('a')},q={round_id:randomUUID(),...sel},day='2026-12-19';const s={...sel,contract:'civilization-applied-delivery-source-observation-v1',classification:'reviewed_applied_source_candidate_hold',utc_day:day,source_position:1,seal_status:'present_unverified',r9_observation_sha256:h('b'),journal_sha256:h('c'),outbox_sha256:h('d'),receipts_sha256:h('e'),reservations_sha256:h('f'),reviewed_receipt_sha256:h('1'),...flags};const r={...sel,contract:'persona-applied-delivery-receiver-observation-v1',classification:'exact_applied_receiver_candidate_hold',utc_day:day,r15_observation_sha256:h('2'),message_sha256:h('3'),signed_identity_sha256:h('4'),receiver_event_sha256:h('5'),receiver_commit_sha256:h('6'),receiver_authority_sha256:h('7'),receiver_acceptance_sha256:h('8'),policy_sha256:h('9'),target_sha256:h('0'),...flags};const o={...sel,contract:'growth-original-signature-observation-v1',source_observation_sha256:s.r9_observation_sha256,outbox_sha256:s.outbox_sha256,journal_sha256:s.journal_sha256,key_id:'key',key_spki_sha256:h('4'),message_sha256:r.message_sha256,signature_sha256:h('7'),signature_reverified:true,seal_verified:false,terminal:false,clearance:false};const z={contract:'civilization-applied-delivery-producer-seal-observation-v1',...sel,utc_day:day,source_position:s.source_position,source_observation_sha256:dig(b(s)),r9_observation_sha256:s.r9_observation_sha256,original_signature_observation_sha256:dig(b(o)),seal_row_sha256:h('2'),cursor_sha256:h('3'),previous_seal_sha256:null,manifest_sha256:h('4'),source_signature_count:1,seal_verified:true,...flags};assert.deepEqual(Object.keys(z),sealKeys);return {q,s,r,o,z};}
function signed(body,i,bytes=sealedOwnerBytes){return {body,signature:sign(null,bytes(body),keys[i].privateKey).toString('base64url')};}
function pair(f,sourcePatch={},receiverPatch={}){const {q,s,r,o,z}=f,seal=b(z),common={version,deployment:config.deployment,...q,seal_sha256:dig(seal),issued_at:now-1,expires_at:now+90};const source=signed({...common,side:'source',key_sha256:fingerprint(keys[2].publicKey),observation_sha256:dig(b(s)),original_sha256:dig(b(o)),source_signed_sha256:null,observation_bytes_base64:b(s),original_bytes_base64:b(o),seal_bytes_base64:seal,...sourcePatch},2);const sourceDigest=sha256(Buffer.concat([sealedOwnerBytes(source.body),Buffer.from(source.signature,'base64url')]));const receiver=signed({...common,side:'receiver',key_sha256:fingerprint(keys[3].publicKey),observation_sha256:dig(b(r)),original_sha256:null,source_signed_sha256:sourceDigest,observation_bytes_base64:b(r),original_bytes_base64:null,seal_bytes_base64:null,...receiverPatch},3);return {source,receiver};}
const actor=()=>({actor_binding_id:randomUUID(),actor_civilization_id:randomUUID(),actor_persona_user_id:randomUUID(),actor_civilization_session_id:randomUUID(),actor_persona_session_id:randomUUID(),authorizing_event_id:randomUUID()});
function records(){const f=fixture(),p=pair(f),ev=v.verifyPair(p,f.q,now).evidence;const review=signed({version:'persona-applied-delivery-review-v1',deployment:config.deployment,operation:'review_applied_delivery_reconciliation',signing_key_sha256:fingerprint(keys[0].publicKey),review_id:randomUUID(),round_id:f.q.round_id,...ev,...actor(),finding:'applied_delivery_candidate_hold',action:'record_applied_delivery_review',issued_at:now,expires_at:now+lifetime},0,reviewBytes);const storedReview=rec.verifyReview({pair:p,selector:f.q,review},now);const approval=signed({version:'persona-applied-delivery-resolution-approval-v1',deployment:config.deployment,operation:'approve_applied_delivery_reconciliation',signing_key_sha256:fingerprint(keys[1].publicKey),review_id:review.body.review_id,approval_id:randomUUID(),decision_id:randomUUID(),round_id:f.q.round_id,...ev,review_receipt_sha256:storedReview.review_receipt_sha256,...actor(),action:'record_applied_delivery_reconciliation',issued_at:now,expires_at:now+lifetime},1,approvalBytes);return {f,p,review,storedReview,approval};}
const extra=[generateKeyPairSync('ed25519'),generateKeyPairSync('ed25519'),...subjects.map(x=>x.key)];
const cfg={...config,intentPublicKey:extra[0].publicKey,completionPublicKey:extra[1].publicKey},stage=createStageContract(cfg),chain=createConsumptionContract(cfg);
const names=['consumer','recovery_authorizer','recovery_executor'];
const roles=Object.fromEntries(names.map(n=>[n,'applied_delivery_'+n]));
const stages=['consume_intent','attest_intent','write_source_receipt','attest_source_receipt','write_completion','attest_completion'];
const kinds=['intent','source','completion'];
const versions={intent:'persona-applied-delivery-consumption-intent-v1',source:'civilization-applied-delivery-source-receipt-v1',completion:'persona-applied-delivery-completion-v1'};
const cp=o=>JSON.parse(JSON.stringify(o));
const pick=(o,ks)=>Object.fromEntries(ks.map(k=>[k,o[k]]));
const pref=(n,o)=>Object.fromEntries(Object.entries(o).map(([k,v])=>[n+'_'+k,v]));
const party=i=>{assert(Number.isInteger(i)&&i>=2&&i<=4);return {...subjects[i-2].party}};
const noSession=o=>pick(o,['binding_id','civilization_id','persona_user_id','appointment_id','operation_key_sha256']);
const signOp=(kind,body,n)=>({body,signature:sign(null,operationBytes(kind,body),extra[n].privateKey).toString('base64url')});
const signChain=(kind,row,key)=>{const body={version:versions[kind],signing_key_sha256:fingerprint(key.publicKey),...row};return {body,signature:sign(null,consumptionBytes(kind,body),key.privateKey).toString('base64url')}};
const digest=(kind,e)=>sha256(Buffer.concat([consumptionBytes(kind,e.body),Buffer.from(e.signature,'base64url')]));

function normalEnvelope(e,at){return signOp('normal',{version:'persona-applied-delivery-consume-operation-v1',operation_id:randomUUID(),signing_key_sha256:e.parties.consumer.operation_key_sha256,...e.target,...pref('actor',e.parties.consumer),issued_at:at,expires_at:Math.min(at+10,e.approval_expires_at)},2)}
function recoveryEnvelopes(e,at){const g=signOp('grant',{version:'persona-applied-delivery-recovery-grant-v1',grant_id:randomUUID(),signing_key_sha256:e.parties.recovery_authorizer.operation_key_sha256,...e.target,...pref('actor',e.parties.recovery_authorizer),...pref('executor',noSession(e.parties.recovery_executor)),issued_at:at,expires_at:at+20},3);const grant_signed_sha256=sha256(Buffer.concat([operationBytes('grant',g.body),Buffer.from(g.signature,'base64url')]));const op=signOp('execute',{version:'persona-applied-delivery-recovery-operation-v1',operation_id:randomUUID(),grant_id:g.body.grant_id,grant_signed_sha256,signing_key_sha256:e.parties.recovery_executor.operation_key_sha256,...e.target,...pref('actor',e.parties.recovery_executor),issued_at:at,expires_at:at+10},4);return {g,op};}

const signForStorage=(kind,row)=>signChain(kind,row,kind==='intent'?extra[0]:kind==='source'?keys[4]:extra[1]);
return {cfg,stage,chain,rec,records,pair,signChain,signForStorage,normalEnvelope,recoveryEnvelopes,party,noSession,pick,stages,kinds};
}
