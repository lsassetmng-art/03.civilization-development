// Pure internal binding contract. Inputs are verified owner-query results, not public JSON.
// An observation hash is not an owner signature or authorization. The runtime adapter must
// independently verify the SQL digests and R12 signature before calling this function.
import {types} from 'node:util';
const need=x=>{if(!x)throw Error('R32_EVIDENCE_BINDING_DENIED')};
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const uid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const day=x=>typeof x==='string'&&/^\d{4}-\d{2}-\d{2}$/.test(x)&&!x.startsWith('0000')&&Number.isFinite(Date.parse(x+'T00:00:00Z'))&&new Date(x+'T00:00:00Z').toISOString().slice(0,10)===x;
const words=x=>x.split(' ');
const sel=words('world event_id wire_sha256');
const flags=words('terminal clearance dispatch_resume day_close');
const sourceDigests=words('r9_observation_sha256 journal_sha256 outbox_sha256 receipts_sha256 reservations_sha256 reviewed_receipt_sha256 observation_sha256');
const receiverDigests=words('r15_observation_sha256 message_sha256 signed_identity_sha256 receiver_event_sha256 receiver_commit_sha256 receiver_authority_sha256 receiver_acceptance_sha256 policy_sha256 target_sha256 observation_sha256');
const sourceKeys=[...sel,'contract','classification','utc_day','source_position','seal_status',...sourceDigests,...flags];
const receiverKeys=[...sel,'contract','classification','utc_day',...receiverDigests,...flags];
const originalKeys=[...sel,'contract','source_observation_sha256','outbox_sha256','journal_sha256','key_id','key_spki_sha256','message_sha256','signature_sha256','signature_reverified','seal_verified','terminal','clearance'];
function rec(x,keys){need(x!==null&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===keys.length);return Object.fromEntries(keys.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d&&d.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]}));}
export function validateSelector(x){const p=rec(x,sel);need(['business','game','governance','streaming','system'].includes(p.world)&&uid(p.event_id)&&hex(p.wire_sha256));return Object.freeze(p);}
export function bindUnsealedReviewEvidence(selector,source,receiver,original,originalObservationSha256){const q=validateSelector(selector),s=rec(source,sourceKeys),r=rec(receiver,receiverKeys),o=rec(original,originalKeys);
 need(s.contract==='civilization-applied-delivery-source-observation-v1'&&s.classification==='reviewed_applied_source_candidate_hold'&&r.contract==='persona-applied-delivery-receiver-observation-v1'&&r.classification==='exact_applied_receiver_candidate_hold'&&o.contract==='growth-original-signature-observation-v1');
 need(sel.every(k=>s[k]===q[k]&&r[k]===q[k]&&o[k]===q[k])&&flags.every(k=>s[k]===false&&r[k]===false));
 need(day(s.utc_day)&&r.utc_day===s.utc_day&&Number.isSafeInteger(s.source_position)&&s.source_position>0&&['absent','present_unverified'].includes(s.seal_status));
 need(sourceDigests.every(k=>hex(s[k]))&&receiverDigests.every(k=>hex(r[k]))&&hex(originalObservationSha256)&&['source_observation_sha256','outbox_sha256','journal_sha256','key_spki_sha256','message_sha256','signature_sha256'].every(k=>hex(o[k])));
 need(o.signature_reverified===true&&o.seal_verified===false&&o.terminal===false&&o.clearance===false&&typeof o.key_id==='string'&&Buffer.byteLength(o.key_id)>=1&&Buffer.byteLength(o.key_id)<=512);
 need(o.source_observation_sha256===s.r9_observation_sha256&&o.outbox_sha256===s.outbox_sha256&&o.journal_sha256===s.journal_sha256&&o.message_sha256===r.message_sha256);
 // Deliberately no caller-supplied seal digest. Independent validation is a separate gate.
 return Object.freeze({world:q.world,event_id:q.event_id,wire_sha256:q.wire_sha256,utc_day:s.utc_day,source_position:s.source_position,source_observation_sha256:s.observation_sha256,receiver_observation_sha256:r.observation_sha256,original_signature_observation_sha256:originalObservationSha256,journal_sha256:s.journal_sha256,outbox_sha256:s.outbox_sha256,receipts_sha256:s.receipts_sha256,reservations_sha256:s.reservations_sha256,reviewed_receipt_sha256:s.reviewed_receipt_sha256,receiver_event_sha256:r.receiver_event_sha256,receiver_commit_sha256:r.receiver_commit_sha256,receiver_authority_sha256:r.receiver_authority_sha256,receiver_acceptance_sha256:r.receiver_acceptance_sha256,policy_sha256:r.policy_sha256,target_sha256:r.target_sha256,seal_validation_sha256:null});
}
