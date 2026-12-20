// Isolated test-only bridge. Digest is supplied by the root-owned orchestration process.
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
import {readFileSync,lstatSync,realpathSync} from 'node:fs';
import {createIsolatedOwnerWriteFixture} from './growth-applied-delivery-sealed-write-fixture-v1/owner-write-fixture.mjs';
const sha=b=>createHash('sha256').update(b).digest('hex');
const hex=s=>typeof s==='string'&&/^[a-f0-9]{64}$/.test(s);
export function decodeOwnerInput(raw,digest){
 assert(Buffer.isBuffer(raw)&&raw.length>0&&raw.length<=600000&&hex(digest)&&sha(raw)===digest,'R37X_BUNDLE_DIGEST');
 const b=JSON.parse(raw.toString('utf8'));assert.deepEqual(Object.keys(b).sort(),['evidence','original','receiver','receiverSha256','seal','source'].sort());
 const input={};for(const k of ['source','original','seal','receiver']){assert(typeof b[k]==='string'&&b[k].length<=131072);const v=Buffer.from(b[k],'base64');assert(v.length>0&&v.toString('base64')===b[k]);input[k]=v;}
 assert(hex(b.receiverSha256));input.receiverSha256=b.receiverSha256;
 const verified=createIsolatedOwnerWriteFixture(input);assert.deepEqual(verified.evidence,b.evidence,'R37X_EVIDENCE_MISMATCH');
 return {input,evidence:verified.evidence};
}
export function readOwnerInput(home,digest){
 assert(/^\/home\/civilization\/\.r29-gov\.[A-Za-z0-9]{8}$/.test(home)&&realpathSync(home)===home);
 const p=home+'/r37x-owner-input.json',st=lstatSync(p);assert(st.isFile()&&!st.isSymbolicLink()&&st.uid===process.getuid()&&(st.mode&0o777)===0o400&&st.size<=600000&&realpathSync(p)===p);
 return decodeOwnerInput(readFileSync(p),digest);
}
