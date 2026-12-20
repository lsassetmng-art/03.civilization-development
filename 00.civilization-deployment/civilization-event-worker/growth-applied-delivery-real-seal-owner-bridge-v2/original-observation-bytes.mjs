// The original verifier is the only authority for the digest. Never use JSON.stringify as a substitute.
import {createHash} from 'node:crypto';
export function exactOriginalObservationBytes(original,canonicalize){
 if(typeof canonicalize!=='function'||!original||!original.evidence||typeof original.observation_sha256!=='string'||! /^[0-9a-f]{64}$/.test(original.observation_sha256))throw Error('R37O_ORIGINAL_OBSERVATION_SHAPE');
 const bytes=canonicalize(original.evidence);
 if(typeof bytes!=='string'||Buffer.byteLength(bytes)===0||Buffer.byteLength(bytes)>98304)throw Error('R37O_ORIGINAL_CANONICAL_BYTES');
 if(createHash('sha256').update(bytes,'utf8').digest('hex')!==original.observation_sha256)throw Error('R37O_ORIGINAL_CANONICAL_DIGEST');
 return bytes;
}
