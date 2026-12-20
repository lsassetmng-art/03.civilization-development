import {test} from 'node:test';
import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {sealKeys,sha256} from './growth-applied-delivery-sealed-contract-v1/sealed-observation.mjs';
const h=x=>x.repeat(64),b=x=>Buffer.from(JSON.stringify(x)).toString('base64'),dig=x=>sha256(Buffer.from(x,'base64')),flags={terminal:false,clearance:false,dispatch_resume:false,day_close:false};
function fixture(){const sel={world:'business',event_id:randomUUID(),wire_sha256:h('a')},q={round_id:randomUUID(),...sel},day='2026-12-19';const s={...sel,contract:'civilization-applied-delivery-source-observation-v1',classification:'reviewed_applied_source_candidate_hold',utc_day:day,source_position:1,seal_status:'present_unverified',r9_observation_sha256:h('b'),journal_sha256:h('c'),outbox_sha256:h('d'),receipts_sha256:h('e'),reservations_sha256:h('f'),reviewed_receipt_sha256:h('1'),...flags};const r={...sel,contract:'persona-applied-delivery-receiver-observation-v1',classification:'exact_applied_receiver_candidate_hold',utc_day:day,r15_observation_sha256:h('2'),message_sha256:h('3'),signed_identity_sha256:h('4'),receiver_event_sha256:h('5'),receiver_commit_sha256:h('6'),receiver_authority_sha256:h('7'),receiver_acceptance_sha256:h('8'),policy_sha256:h('9'),target_sha256:h('0'),...flags};const o={...sel,contract:'growth-original-signature-observation-v1',source_observation_sha256:s.r9_observation_sha256,outbox_sha256:s.outbox_sha256,journal_sha256:s.journal_sha256,key_id:'key',key_spki_sha256:h('4'),message_sha256:r.message_sha256,signature_sha256:h('7'),signature_reverified:true,seal_verified:false,terminal:false,clearance:false};const z={contract:'civilization-applied-delivery-producer-seal-observation-v1',...sel,utc_day:day,source_position:s.source_position,source_observation_sha256:dig(b(s)),r9_observation_sha256:s.r9_observation_sha256,original_signature_observation_sha256:dig(b(o)),seal_row_sha256:h('2'),cursor_sha256:h('3'),previous_seal_sha256:null,manifest_sha256:h('4'),source_signature_count:1,seal_verified:true,...flags};assert.deepEqual(Object.keys(z),sealKeys);return {q,s,r,o,z};}
function input(){let {s,r,o,z}=fixture();return {source:Buffer.from(JSON.stringify(s)),original:Buffer.from(JSON.stringify(o)),seal:Buffer.from(JSON.stringify(z)),receiver:Buffer.from(JSON.stringify(r)),receiverSha256:dig(b(r))};}

import {createIsolatedOwnerWriteFixture} from './growth-applied-delivery-sealed-write-fixture-v1/owner-write-fixture.mjs';
import {decodeOwnerInput,readOwnerInput} from './owner-input.mjs';
function bundle(){const a=input();const e=createIsolatedOwnerWriteFixture(a).evidence;return {...Object.fromEntries(['source','original','seal','receiver'].map(k=>[k,a[k].toString('base64')])),receiverSha256:a.receiverSha256,evidence:e};}
const bytes=x=>Buffer.from(JSON.stringify(x));const decode=x=>decodeOwnerInput(bytes(x),sha256(bytes(x)));
test('exact owner bytes and twenty evidence fields',()=>{const a=bundle(),r=decode(a);assert.deepEqual(r.evidence,a.evidence);assert.equal(Object.keys(r.evidence).length,20);for(const k of ['source','original','seal','receiver'])assert.equal(r.input[k].toString('base64'),a[k]);});
test('wrong root digest',()=>assert.throws(()=>decodeOwnerInput(bytes(bundle()),'0'.repeat(64))));
test('missing root digest',()=>assert.throws(()=>decodeOwnerInput(bytes(bundle()))));
test('extra field',()=>assert.throws(()=>decode({...bundle(),extra:true})));
test('noncanonical base64',()=>{const a=bundle();a.source+='\n';assert.throws(()=>decode(a));});
test('tampered source with recomputed bundle hash',()=>{const a=bundle();a.source=Buffer.concat([Buffer.from(a.source,'base64'),Buffer.from(' ')]).toString('base64');assert.throws(()=>decode(a));});
test('tampered receiver digest',()=>{const a=bundle();a.receiverSha256='0'.repeat(64);assert.throws(()=>decode(a));});
test('tampered expected evidence',()=>{const a=bundle();a.evidence={...a.evidence,wire_sha256:'0'.repeat(64)};assert.throws(()=>decode(a));});
test('valid evidence from a different target',()=>{const a=bundle(),b=bundle();a.evidence=b.evidence;assert.throws(()=>decode(a));});
test('reject arbitrary path',()=>assert.throws(()=>readOwnerInput('/tmp', '0'.repeat(64))));
