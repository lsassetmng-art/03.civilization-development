// Disposable isolation fixture only. Does not grant a permit, stop authority, or runtime access.
import assert from 'node:assert/strict';
export function createCivilizationFreshStopProbe({command,permit,write,selector,readEpochs,checkFresh,rollbackWrite,assertAbsent}){
 assert.equal(command.proof.owner,'civilization');assert.equal(command.proof.stage,'write_source_receipt');assert.equal(selector.stage,'write_source_receipt');
 assert.equal(command.proof.operation.body.operation_id,selector.operation_id);assert.equal(permit.body.destination,'civilization');assert.equal(permit.body.operation_id,selector.operation_id);assert.equal(write.proof.body.operation_id,selector.operation_id);assert.deepEqual(write.request.selector,selector);
 assert.match(write.proof.signed_sha256,/^[0-9a-f]{64}$/);
 for(const fn of [readEpochs,checkFresh,rollbackWrite,assertAbsent])assert.equal(typeof fn,'function');
 const cert=Object.freeze({selector:Object.freeze({...selector}),permit_sha256:write.proof.signed_sha256});let state='new';
 const fresh=async()=>{const epochs=await readEpochs();assert(Array.isArray(epochs)&&epochs.length===2&&epochs.every(Number.isSafeInteger));for(const at of epochs)checkFresh(command,permit,at)};
 return Object.freeze({certificate:cert,async prepare(){assert.equal(state,'new');state='preparing';await fresh();await assertAbsent();const r=await rollbackWrite();assert.equal(r.operation_id,selector.operation_id);assert.equal(r.commit_confirmed,false);await fresh();await assertAbsent();state='prepared'},async deny(){assert.equal(state,'prepared');state='denying';await fresh();await assert.rejects(rollbackWrite,e=>e?.code==='P0001'&&e?.message==='R37C_C_PERMIT_STALE_FENCE');await fresh();await assertAbsent();state='denied'}});
}
