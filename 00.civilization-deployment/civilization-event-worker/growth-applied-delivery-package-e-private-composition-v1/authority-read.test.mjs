import {test} from 'node:test';
import assert from 'node:assert/strict';
import {verifyAuthorityTransactions} from './authority-read.mjs';
const pMethods=['read','readApproval','readInitialHistory','requirePin','session','active'];
const cMethods=['read','actor','target'];
function fixture(fail=''){
 const calls=[];let now=100;const step=async(s,v)=>{calls.push(s);if(fail===s)throw Error(s);return v};
 const make=k=>({authority:Object.fromEntries((k==='issuer'?pMethods:cMethods).map(m=>[m,()=>step(k+'.'+m,true)])),lock:()=>step(k+'.lock',fail===k+'.lock.false'?false:true),check:()=>step(k+'.check',fail===k+'.check.false'?false:true),rollback:()=>step(k+'.rollback'),close:()=>step(k+'.close'),finish:()=>{throw Error('COMMIT_FORBIDDEN')},ledger:{},reservation:{}});
 const run=()=>verifyAuthorityTransactions(async k=>{await step(k+'.open');return make(k)}, {async build(ports,t){await step('build');assert.deepEqual(Object.keys(ports),['authority']);assert.deepEqual(Object.keys(ports.authority.persona),pMethods);assert.deepEqual(Object.keys(ports.authority.civilization),cMethods);assert.equal(t,100);await ports.authority.persona.session({});await ports.authority.civilization.actor('ref',{});if(fail==='expired')now=110;return {proof:{expires_at:110}};}},()=>now);
 return {run,calls};
}
test('success: locks Persona then Civilization; rollback/close reverse; no write or commit',async()=>{const x=fixture();assert.equal(await x.run(),true);assert.deepEqual(x.calls,['issuer.open','issuer.lock','peer.open','peer.lock','build','issuer.session','peer.actor','issuer.check','peer.check','peer.rollback','issuer.rollback','peer.close','issuer.close']);});
for(const fail of ['issuer.open','issuer.lock','issuer.lock.false','peer.open','peer.lock','peer.lock.false','build','issuer.session','peer.actor','issuer.check','issuer.check.false','peer.check','peer.check.false','peer.rollback','issuer.rollback','peer.close','issuer.close','expired'])test('deny and clean up: '+fail,async()=>{const x=fixture(fail);assert.equal(await x.run(),false);if(x.calls.includes('issuer.open')&&fail!=='issuer.open'){assert(x.calls.includes('issuer.rollback'));assert(x.calls.includes('issuer.close'))}if(x.calls.includes('peer.open')&&fail!=='peer.open'){assert(x.calls.includes('peer.rollback'));assert(x.calls.includes('peer.close'))}});
