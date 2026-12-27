import test from 'node:test';import assert from 'node:assert/strict';import {createHash,generateKeyPairSync,randomUUID,sign,verify} from 'node:crypto';
import {fenceBytes} from '../growth-applied-delivery-package-c-destination-fence-v1/fence.mjs';
import {createClaimBoundSigner,createClaimBoundSigningPort} from './claim-bound-signer.mjs';
const sha=x=>createHash('sha256').update(x).digest('hex');
function fixture(side='persona'){
 const key=generateKeyPairSync('ed25519'),der=key.publicKey.export({format:'der',type:'spki'}),at=1800000000;
 const trustedConfig={deployment:'fixture',destination:side,permit_public_key_base64:der.toString('base64')};
 const b={version:'r37c-c-destination-permit-v1',destination:side,deployment:'fixture',signing_key_sha256:sha(der),intent_id:randomUUID(),world:'business',event_id:randomUUID(),wire_sha256:'a'.repeat(64),stage:side==='persona'?'consume_intent':'write_source_receipt',operation_id:randomUUID(),operation_sha256:'b'.repeat(64),grant_id:null,grant_sha256:null,manifest_sha256:'c'.repeat(64),command_sha256:'d'.repeat(64),reservation_expires_at:at+100,reserved_at:at-1,fence_revision:1,fence_sha256:'e'.repeat(64),permit_id:randomUUID(),prior_operation_id:null,prior_nonexecution_sha256:null,issued_at:at,expires_at:at+60};
 const raw=fenceBytes('permit',b),q={operation_id:b.operation_id,canonical_sha256:sha(raw)},f={key,trustedConfig,b,raw,q,at,used:false,calls:0};
 f.admit=async x=>{f.calls++;assert.deepEqual(x,q);if(f.used)return {status:'UNKNOWN',body:null,canonical_sha256:null};f.used=true;return {status:'COMMITTED',body:{...b},canonical_sha256:q.canonical_sha256}};
 f.make=(extra={})=>createClaimBoundSigner({trustedConfig,privateKey:key.privateKey,admit:f.admit,clock:()=>f.at,...extra});
 return f;
}
for(const side of ['persona','civilization'])test('fixed purpose signature '+side,async()=>{const f=fixture(side),s=f.make(),port=createClaimBoundSigningPort({trustedConfig:f.trustedConfig,requestSignature:q=>s.issue(q)});assert(verify(null,f.raw,f.key.publicKey,Buffer.from(await port(f.raw),'base64url')));assert.equal(f.calls,1);await assert.rejects(port(f.raw));});
test('same durable admission never signs again across instances',async()=>{const f=fixture();await f.make().issue(f.q);await assert.rejects(f.make().issue(f.q));});
test('concurrent signer instances share atomic admission',async()=>{const f=fixture(),r=await Promise.allSettled([f.make().issue(f.q),f.make().issue(f.q)]);assert.equal(r.filter(x=>x.status==='fulfilled').length,1)});
for(const status of ['UNKNOWN','ROLLED_BACK','ABSENT','PENDING'])test('uncertain admission never returns signature '+status,async()=>{const f=fixture();await assert.rejects(f.make({admit:async()=>({status,body:f.b,canonical_sha256:f.q.canonical_sha256})}).issue(f.q))});
for(const field of ['deployment','destination','signing_key_sha256','operation_id','fence_sha256','command_sha256','manifest_sha256','permit_id'])test('mismatching authoritative body '+field,async()=>{const f=fixture(),body={...f.b,[field]:'x'};await assert.rejects(f.make({admit:async()=>({status:'COMMITTED',body,canonical_sha256:f.q.canonical_sha256})}).issue(f.q))});
test('expired claim denied',async()=>{const f=fixture();f.at=f.b.expires_at;await assert.rejects(f.make().issue(f.q))});
test('future claim denied',async()=>{const f=fixture();f.at--;await assert.rejects(f.make().issue(f.q))});
test('wrong key fails construction',()=>{const f=fixture();assert.throws(()=>f.make({privateKey:generateKeyPairSync('ed25519').privateKey}))});
for(const q of [{raw:'arbitrary'},{operation_id:'x',canonical_sha256:'a'.repeat(64)},null])test('invalid request never reaches admission '+JSON.stringify(q),async()=>{const f=fixture();await assert.rejects(f.make().issue(q));assert.equal(f.calls,0)});
test('request accessor denied without invocation',async()=>{const f=fixture(),q={get operation_id(){throw Error('accessor invoked')},canonical_sha256:f.q.canonical_sha256};await assert.rejects(f.make().issue(q),/R37D_SIGNER_DENIED/);assert.equal(f.calls,0)});
test('adapter does not send raw bytes',async()=>{const f=fixture();const s=f.make();const port=createClaimBoundSigningPort({trustedConfig:f.trustedConfig,requestSignature:async q=>{assert.deepEqual(Object.keys(q).sort(),['canonical_sha256','operation_id']);return s.issue(q)}});await port(f.raw)});
test('adapter rejects raw arbitrary domain before network',async()=>{const f=fixture();const port=createClaimBoundSigningPort({trustedConfig:f.trustedConfig,requestSignature:()=>{throw Error('unexpected')}});await assert.rejects(port(Buffer.from('anything')),/R37D_SIGNER_DENIED/)});
test('adapter rejects wrong signature',async()=>{const f=fixture(),other=generateKeyPairSync('ed25519');const port=createClaimBoundSigningPort({trustedConfig:f.trustedConfig,requestSignature:async q=>({...q,signature:sign(null,f.raw,other.privateKey).toString('base64url')})});await assert.rejects(port(f.raw))});
test('adapter rejects response digest mismatch',async()=>{const f=fixture(),s=f.make();const port=createClaimBoundSigningPort({trustedConfig:f.trustedConfig,requestSignature:async q=>({...await s.issue(q),canonical_sha256:'f'.repeat(64)})});await assert.rejects(port(f.raw))});
