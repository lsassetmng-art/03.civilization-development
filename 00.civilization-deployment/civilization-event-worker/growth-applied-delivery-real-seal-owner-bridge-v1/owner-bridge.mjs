// Isolated integration adapter only. Input bytes must come from pinned owner readers.
// No production signing key, DB write, human approval or execution capability.
import assert from 'node:assert/strict';
import {generateKeyPairSync,randomUUID,sign} from 'node:crypto';
import {fingerprint} from '../growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {version,sealedOwnerBytes,sha256,createSealedObservationVerifier} from '../growth-applied-delivery-sealed-contract-v1/sealed-observation.mjs';
const flags=['terminal','clearance','dispatch_resume','day_close'];
const b64=b=>b.toString('base64');
const exact=(x,ks)=>assert.deepEqual(Object.keys(x).sort(),[...ks].sort());
export function verifyIsolatedOwnerBytes(input){
 exact(input,['source','original','seal','receiver','receiverSha256']);
 for(const k of ['source','original','seal','receiver'])assert(Buffer.isBuffer(input[k])&&input[k].length>0&&input[k].length<=98304);
 const s=JSON.parse(input.source),o=JSON.parse(input.original),z=JSON.parse(input.seal),r=JSON.parse(input.receiver);
 assert.equal(sha256(input.source),z.source_observation_sha256);assert.equal(sha256(input.original),z.original_signature_observation_sha256);assert.equal(sha256(input.receiver),input.receiverSha256);
 assert.equal(s.seal_status,'present_unverified');assert.equal(z.seal_verified,true);assert.equal(o.signature_reverified,true);assert.equal(o.seal_verified,false);
 const selector={round_id:randomUUID(),world:z.world,event_id:z.event_id,wire_sha256:z.wire_sha256};
 for(const x of [s,o,r])for(const k of ['world','event_id','wire_sha256'])assert.equal(x[k],selector[k]);
 const keys=Array.from({length:5},()=>generateKeyPairSync('ed25519'));
 const config={deployment:'r37b-isolated-owner-bridge-v1',...Object.fromEntries(['reviewPublicKey','approvalPublicKey','sourceObservationPublicKey','receiverObservationPublicKey','receiptPublicKey'].map((k,i)=>[k,keys[i].publicKey]))};
 const now=Math.floor(Date.now()/1000), common={version,deployment:config.deployment,...selector,seal_sha256:sha256(input.seal),issued_at:now,expires_at:now+90};
 const signed=(body,i)=>({body,signature:sign(null,sealedOwnerBytes(body),keys[i].privateKey).toString('base64url')});
 const source=signed({...common,side:'source',key_sha256:fingerprint(keys[2].publicKey),observation_sha256:sha256(input.source),original_sha256:sha256(input.original),source_signed_sha256:null,observation_bytes_base64:b64(input.source),original_bytes_base64:b64(input.original),seal_bytes_base64:b64(input.seal)},2);
 const sourceDigest=sha256(Buffer.concat([sealedOwnerBytes(source.body),Buffer.from(source.signature,'base64url')]));
 const receiver=signed({...common,side:'receiver',key_sha256:fingerprint(keys[3].publicKey),observation_sha256:input.receiverSha256,original_sha256:null,source_signed_sha256:sourceDigest,observation_bytes_base64:b64(input.receiver),original_bytes_base64:null,seal_bytes_base64:null},3);
 const verifier=createSealedObservationVerifier(config),pair={source,receiver},result=verifier.verifyPair(pair,selector,now);
 assert.equal(Object.keys(result.evidence).length,20);assert.equal(result.evidence.seal_validation_sha256,sha256(input.seal));for(const k of flags)assert.equal(result[k],false);
 // Wrong round, tampering, expiry must be refused by the unchanged canonical verifier.
 assert.throws(()=>verifier.verifyPair(pair,{...selector,round_id:randomUUID()},now));
 assert.throws(()=>verifier.verifyPair({...pair,source:{...source,signature:'A'.repeat(86)}},selector,now));
 assert.throws(()=>verifier.verifyPair(pair,selector,now+90));
 return Object.freeze({evidence:result.evidence,round_id:selector.round_id,source_signed_sha256:result.source_signed_sha256,receiver_signed_sha256:result.receiver_signed_sha256,...Object.fromEntries(flags.map(k=>[k,false]))});
}
