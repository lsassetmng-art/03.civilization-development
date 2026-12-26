import assert from 'node:assert/strict';
import {randomUUID} from 'node:crypto';
import {sha} from '../growth-applied-delivery-package-b-coinstall-v2/fixture-signatures.mjs';
export async function seedHandoff(q,{sessionId,tokenHash,ref,identity},reproduce=false){
 const state=sha(randomUUID()),verifier=sha(randomUUID());
 if(reproduce){
  await q('SAVEPOINT r37ca_seed_rls');
  try{await assert.rejects(q("INSERT INTO civilization_auth.os_handoff(code_hash,source_session_id,audience_os_code,state_hash,verifier_hash,issued_at,expires_at,consumed_at) VALUES($1,$2,'persona',$3,$4,clock_timestamp()-interval '10 seconds',clock_timestamp()+interval '100 seconds',clock_timestamp()-interval '1 second')",[ref,sessionId,state,verifier]),e=>e?.code==='42501');}
  finally{await q('ROLLBACK TO SAVEPOINT r37ca_seed_rls');await q('RELEASE SAVEPOINT r37ca_seed_rls')}
 }
 const issue=await q("SELECT civilization_auth.issue_os_handoff($1,'persona',$2,$3,$4)::text AS expiry",[tokenHash,ref,state,verifier]);
 assert.equal(issue.rows.length,1);assert.equal(typeof issue.rows[0].expiry,'string');assert(issue.rows[0].expiry.length>0,'canonical issue denied');
 const pending=await q('SELECT source_session_id::text AS sid,consumed_at IS NULL AS pending FROM civilization_auth.os_handoff WHERE code_hash=$1',[ref]);assert.deepEqual(pending.rows,[{sid:sessionId,pending:true}]);
 const consume=await q("SELECT civilization_id FROM civilization_auth.consume_os_handoff('persona',$1,$2,$3)",[ref,state,verifier]);assert.deepEqual(consume.rows,[{civilization_id:identity}]);
 const consumed=await q('SELECT source_session_id::text AS sid,consumed_at IS NOT NULL AS consumed FROM civilization_auth.os_handoff WHERE code_hash=$1',[ref]);assert.deepEqual(consumed.rows,[{sid:sessionId,consumed:true}]);
}
