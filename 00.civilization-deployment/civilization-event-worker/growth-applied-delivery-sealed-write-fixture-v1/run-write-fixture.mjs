// Test-only composition root. Only an isolated runner may supply ports, actors, and owner readers.
import assert from 'node:assert/strict';
import {createIsolatedOwnerWriteFixture} from './owner-write-fixture.mjs';
import {createSealedRecordVerifier} from '../growth-applied-delivery-sealed-contract-v1/sealed-record.mjs';
import {createSealedReviewService,createSealedApprovalService} from '../growth-applied-delivery-sealed-authority-v2/sealed-authority-service.mjs';
const flags={terminal:false,clearance:false,dispatch_resume:false,day_close:false};
const keys=['actor_binding_id','actor_civilization_id','actor_persona_user_id','actor_civilization_session_id','actor_persona_session_id','authorizing_event_id'];
const actor=x=>{assert(x&&Object.getPrototypeOf(x)===Object.prototype);assert.deepEqual(Object.keys(x).sort(),['actor','accessToken','handoffRef'].sort());assert.deepEqual(Object.keys(x.actor).sort(),[...keys].sort());for(const k of keys)assert(typeof x.actor[k]==='string'&&x.actor[k].length>0);assert(typeof x.accessToken==='string'&&x.accessToken.length>0&&/^[a-f0-9]{64}$/.test(x.handoffRef));return x;};
export async function runIsolatedSealedWriteFixture({input,reviewer,approver,authVerifier,ports,readReview,readApproval}){
 reviewer=actor(reviewer);approver=actor(approver);
 for(const k of ['actor_binding_id','actor_civilization_id','actor_persona_user_id','authorizing_event_id'])assert.notEqual(reviewer.actor[k],approver.actor[k],'R37W_ACTORS_NOT_INDEPENDENT');
 const names=['personaReview','personaApproval','civilizationReview','civilizationApproval'];assert.deepEqual(Object.keys(ports).sort(),names.sort());assert.equal(new Set(Object.values(ports)).size,4);for(const p of Object.values(ports))assert.equal(typeof p.begin,'function');assert.equal(typeof readReview,'function');assert.equal(typeof readApproval,'function');
 const f=createIsolatedOwnerWriteFixture(input),verify=createSealedRecordVerifier(f.config);
 const review=f.signReview(reviewer.actor),q={pair:f.pair,selector:f.selector,review};
 const expected=verify.verifyReview(q);
 const r=await createSealedReviewService({config:f.config,authVerifier,personaDb:ports.personaReview,civilizationDb:ports.civilizationReview}).run({...q,accessToken:reviewer.accessToken,handoffRef:reviewer.handoffRef});
 assert.deepEqual(r,{review_id:expected.review_id,review_receipt_sha256:expected.review_receipt_sha256,...flags});
 // Authoritative post-COMMIT read is mandatory. No approval on unknown or mismatch.
 const stored=await readReview(expected.review_id);assert.deepEqual(stored,expected,'R37W_REVIEW_OWNER_READ_MISMATCH');
 const approval=f.signApproval(approver.actor,stored.review_receipt_sha256),expectedApproval=verify.verifyApproval({storedReview:stored,approval});
 const a=await createSealedApprovalService({config:f.config,authVerifier,personaDb:ports.personaApproval,civilizationDb:ports.civilizationApproval}).run({approval,accessToken:approver.accessToken,handoffRef:approver.handoffRef});
 assert.deepEqual(a,{approval_id:expectedApproval.approval_id,decision_id:expectedApproval.decision_id,approval_signed_sha256:expectedApproval.signed_sha256,...flags});
 // Owner reader returns the exact seven persisted fields, not service flags.
 const actual=await readApproval(expectedApproval.approval_id),persisted=Object.fromEntries(Object.entries(expectedApproval).filter(([k])=>!Object.hasOwn(flags,k)));
 assert.deepEqual(actual,persisted,'R37W_APPROVAL_OWNER_READ_MISMATCH');
 assert.deepEqual(await readReview(expected.review_id),expected,'R37W_REVIEW_OWNER_READ_DRIFT');
 return Object.freeze({review:r,approval:a,evidence:f.evidence,...flags});
}
