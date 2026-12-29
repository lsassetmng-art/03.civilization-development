// Signed synthetic fences; no database stop or commit is asserted by this test.
import test from 'node:test';import assert from 'node:assert/strict';
import {createHash,generateKeyPairSync,randomUUID,sign} from 'node:crypto';
import {createFenceVerifier,fenceBytes,classifyStopFences} from './frozen/growth-applied-delivery-package-c-destination-fence-v1/fence.mjs';
const now=2000000000,sha=b=>createHash('sha256').update(b).digest('hex'),der=k=>k.publicKey.export({type:'spki',format:'der'});
const expected={deployment:'r37d-isolated-stop-proof',revision:2,manifest_sha256:sha('fixture manifest'),change_ref:randomUUID()};
function party(destination){const control=generateKeyPairSync('ed25519'),permit=generateKeyPairSync('ed25519');const ver=createFenceVerifier({deployment:expected.deployment,destination,control_public_key_base64:der(control).toString('base64'),permit_public_key_base64:der(permit).toString('base64')});return {ver,make(overrides={}){const body={version:'r37c-c-destination-fence-v1',destination,signing_key_sha256:sha(der(control)),...expected,enabled:false,prior_fence_sha256:sha('prior-'+destination),issued_at:now,expires_at:now+60,...overrides};const signature=sign(null,fenceBytes('fence',body),control.privateKey).toString('base64url');const p=ver.fence({body,signature},now).proof;return ver.observeFence({state:'committed',proof:p},now)}}}
const p=party('persona'),c=party('civilization');const check=(a,b,ok)=>{const x=classifyStopFences(expected,a,b);assert.equal(x.status,ok?'STOP_FENCES_OBSERVED_HOLD':'STOP_UNCONFIRMED_HOLD');for(const k of ['execution_authorized','retry_allowed','release'])assert.equal(x[k],false)};
test('same change, revision and manifest with both signed observations',()=>check(p.make(),c.make(),true));
test('one missing fence cannot confirm stop',()=>check(p.make(),c.ver.observeFence({state:'absent',proof:null},now),false));
test('one unknown fence cannot confirm stop',()=>check(p.ver.observeFence({state:'unknown',proof:null},now),c.make(),false));
test('different change_ref cannot confirm stop',()=>check(p.make(),c.make({change_ref:randomUUID()}),false));
test('different revision cannot confirm stop',()=>check(p.make({revision:3}),c.make(),false));
test('different manifest or enabled fence cannot confirm stop',()=>{check(p.make({manifest_sha256:sha('other')}),c.make(),false);check(p.make(),c.make({enabled:true}),false)});
test('unbranded copy or swapped owner cannot confirm stop',()=>{check({...p.make()},c.make(),false);check(c.make(),p.make(),false)});
