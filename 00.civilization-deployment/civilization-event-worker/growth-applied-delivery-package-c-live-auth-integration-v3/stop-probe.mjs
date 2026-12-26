// Isolation-only assertions; the production verifier and DB guards are not changed.
import assert from 'node:assert/strict';
export function assertFreshStopProbe(command,permit,dbNow){
 const op=command.proof.operation.body, p=permit.body;
 assert(Number.isSafeInteger(dbNow)&&Number.isSafeInteger(op.issued_at)&&Number.isSafeInteger(op.expires_at)&&Number.isSafeInteger(p.issued_at)&&Number.isSafeInteger(p.expires_at));
 assert.equal(command.proof.expires_at,op.expires_at);assert.equal(p.operation_id,op.operation_id);assert.equal(p.reservation_expires_at,op.expires_at);
 assert(op.issued_at<=dbNow&&dbNow<op.expires_at&&p.issued_at<=dbNow&&dbNow<p.expires_at,'R37C_C_STOP_PROBE_NOT_FRESH');
}
export function exactDenial(code,message){return e=>e?.code===code&&e?.message===message;}
