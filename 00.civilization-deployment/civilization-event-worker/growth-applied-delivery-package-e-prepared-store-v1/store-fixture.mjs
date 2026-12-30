import {test} from 'node:test';
import assert from 'node:assert/strict';
import {generateKeyPairSync,randomUUID,sign,createHash} from 'node:crypto';
import {createLiveScenario} from '../growth-applied-delivery-package-e-operation-preparation-v1/test-scenario.mjs';
import {createOperationPreparation} from '../growth-applied-delivery-package-e-operation-preparation-v1/operation-preparation.mjs';
import {fingerprint} from '../growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {operationBytes} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
import {chainKeys,consumptionBytes} from '../growth-applied-delivery-sealed-contract-v1/consumption-chain.mjs';
const sha=x=>createHash('sha256').update(x).digest('hex'),pin=sha('fixture-pin');
const names=['consumer','recovery_authorizer','recovery_executor']; export const now=1800000000;
export const signPlan=(d,k)=>({body:d.body,signature:sign(null,operationBytes(d.kind,d.body),k.privateKey).toString('base64url')});
export function setup(){
 let t=now;const subjects=names.map(role=>{const key=generateKeyPairSync('ed25519');return {role,key,party:{binding_id:randomUUID(),civilization_id:'C-'+randomUUID(),persona_user_id:randomUUID(),appointment_id:randomUUID(),operation_key_sha256:fingerprint(key.publicKey),civilization_session_id:randomUUID(),persona_session_id:randomUUID()}}});
 const parties=Object.fromEntries(subjects.map(x=>[x.role,x.party])),keys=Object.fromEntries(subjects.map(x=>[x.role,x.key]));
 const s=createLiveScenario('r37e-preparation-fixture',now,60,subjects),r=s.records(),v=s.rec.verifyApproval({storedReview:r.storedReview,approval:r.approval},now),storedApproval=s.pick(v,['approval_id','decision_id','review_id','review_receipt_sha256','canonical_bytes_hex','signature_hex','signed_sha256']);
 const {candidate}=s.chain.verifyCandidate({storedReview:r.storedReview,storedApproval,approval:r.approval,intent_id:randomUUID()},now),selector=s.pick(candidate,['deployment','intent_id','world','event_id','wire_sha256']);
 const reads=Object.fromEntries(s.kinds.map(k=>[k,{selector:{...selector},state:'absent',row:null,envelope:null}]));
 const activeReads=Object.fromEntries(subjects.map(({role,key,party})=>{const id='r37c-v4:'+randomUUID();return [role,{appointment_id:party.appointment_id,key:{registry:{signing_key_id:id,alg:'ed25519',public_key_base64:key.publicKey.export({type:'spki',format:'der'}).toString('base64'),is_enabled:true,is_active:true,is_revoked:false,revoked_at:null},binding:{key_binding_id:randomUUID(),signing_key_id:id,spki_sha256:party.operation_key_sha256,deployment:s.cfg.deployment,purpose:'execution_operation',role_code:'applied_delivery_'+role,binding_id:party.binding_id,civilization_id:party.civilization_id,persona_user_id:party.persona_user_id,enrollment_evidence_sha256:sha(role),valid_from_epoch:now-10,valid_until_epoch:now+200},binding_revocation_exists:false,registry_revocation_exists:false}}]}));
 const base={selector,reads,storedReview:r.storedReview,storedApproval,approval_recorded_at:now,observation_pair:r.p,observed_at:now,consumer:parties.consumer,history:null,recovery_authorizer:null,recovery_executor:null};
 const normal={context:base,activeReads:{consumer:activeReads.consumer},sessionExpires:{consumer:now+45}};
 const prep=createOperationPreparation({stageConfig:s.cfg,manifestSha256:pin,clock:()=>t});
 const draft=()=>prep.prepareNormal(normal),normalSigned=()=>({operation:signPlan(draft(),keys.consumer),grant:null,attestation:null,prior_operation_id:null});
 const normalActor=()=>({...parties.consumer,role:'applied_delivery_consumer',expires_at:now+45});
 const recovery=()=>{const signed=normalSigned();const record=prep.seal(normal,signed);const row={...candidate,recorded_at:now};const history={operation:record.request.operation,consumer:parties.consumer,active_reads:normal.activeReads,observation_pair:r.p,observed_at:now};const input={context:{...base,reads:{...reads,intent:{selector:{...selector},state:'committed_unsigned',row,envelope:null}},consumer:s.noSession(parties.consumer),history,recovery_authorizer:parties.recovery_authorizer,recovery_executor:parties.recovery_executor},activeReads,sessionExpires:{recovery_authorizer:now+50,recovery_executor:now+40}};t=now+1;return {input,attestation:s.signForStorage('intent',row)};};
 return {s,r,candidate,selector,reads,keys,parties,prep,normal,draft,normalSigned,normalActor,recovery,time:x=>t=x,activeReads};
}
export const credentials=n=>({persona_access_token:'synthetic-test-token-'+n,civilization_session_ref:'synthetic-test-ref-'+n});
// Exact previous synthetic setup; clock injection is test-only.
export {pin};
