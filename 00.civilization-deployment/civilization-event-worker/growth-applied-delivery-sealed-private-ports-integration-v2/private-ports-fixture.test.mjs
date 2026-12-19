import assert from 'node:assert/strict';
import {readFileSync,realpathSync} from 'node:fs';
import {randomUUID} from 'node:crypto';
import pg from 'pg';
import {createSealedPgPort} from './sealed-authority-pg.mjs';
const [work,portStr]=process.argv.slice(2),port=Number(portStr);
assert(work&&realpathSync(work)===work&&realpathSync(work+'/s')===work+'/s'&&readFileSync(work+'/db/PG_VERSION','utf8').trim()==='17'&&Number.isInteger(port)&&port>1024&&port<=65535);
const ca=readFileSync(work+'/db/server.crt'),password=readFileSync(work+'/fixture-password','utf8').trim();
const map={
 'persona-review':['persona_fixture','r37p_fixture_review','r37b_sealed_review_writer_v1'],
 'persona-approval':['persona_fixture','r37p_fixture_approval','r37b_sealed_approval_writer_v1'],
 'civilization-review':['postgres','r37p_fixture_civ_review','r37b_civ_sealed_review_v1'],
 'civilization-approval':['postgres','r37p_fixture_civ_approval','r37b_civ_sealed_approval_v1']
};
const config=k=>({host:'localhost',port,database:map[k][0],user:map[k][1],password,ca});
const make=k=>createSealedPgPort(k,config(k),pg.Client);
async function owner(database,q,values=[]){const c=new pg.Client({host:work+'/s',port,database,user:'d23b_fixture_super',ssl:false});try{await c.connect();return (await c.query(q,values)).rows;}finally{await c.end();}}
async function withTx(k,fn){const t=await make(k).begin();try{return await fn(t);}finally{try{await t.rollback();}finally{await t.close();}}}
async function direct(k,fn){const c=new pg.Client({...config(k),ssl:{ca,rejectUnauthorized:true}});try{await c.connect();await c.query('BEGIN');await c.query('SET LOCAL ROLE '+map[k][2]);return await fn(c);}finally{await c.end();}}
const sc='persona_applied_delivery_admin',rt=sc+'.applied_delivery_review_v1',at=sc+'.applied_delivery_approval_v1';
const [row]=await owner('persona_fixture',`SELECT jsonb_build_object('review_id',review_id,'canonical_bytes_hex',encode(canonical_bytes,'hex'),'signature_hex',encode(signature_bytes,'hex'),'source_envelope_hex',encode(source_envelope_bytes,'hex'),'receiver_envelope_hex',encode(receiver_envelope_bytes,'hex'),'seal_validation_hex',encode(seal_validation_bytes,'hex'),'signed_sha256',encode(signed_sha256,'hex'),'review_receipt_sha256',encode(review_receipt_sha256,'hex')) AS record, body FROM ${rt} WHERE seal_validation_bytes IS NOT NULL`);assert(row);
const [arow]=await owner('persona_fixture',`SELECT jsonb_build_object('canonical_bytes_hex',encode(canonical_bytes,'hex'),'signature_hex',encode(signature_bytes,'hex'),'signed_sha256',encode(signed_sha256,'hex')) AS record FROM ${at}`);assert(arow);
const [unsealed]=await owner('persona_fixture',`SELECT review_id FROM ${rt} WHERE seal_validation_bytes IS NULL ORDER BY review_id LIMIT 1`);assert(unsealed);
const [active]=await owner('postgres',`SELECT b.binding_id,b.civilization_id,b.persona_user_id FROM civilization_auth.persona_identity_binding b JOIN civilization_auth.account a ON a.account_id=b.account_id WHERE a.account_status='active' AND NOT EXISTS(SELECT 1 FROM civilization_auth.persona_identity_binding_revocation r WHERE r.binding_id=b.binding_id) ORDER BY b.binding_id LIMIT 1`);assert(active);
const [revoked]=await owner('postgres',`SELECT b.binding_id,b.civilization_id,b.persona_user_id FROM civilization_auth.persona_identity_binding b JOIN civilization_auth.persona_identity_binding_revocation r USING(binding_id) ORDER BY b.binding_id LIMIT 1`);assert(revoked);
const bFor=x=>({...row.body,actor_binding_id:x.binding_id,actor_civilization_id:x.civilization_id,actor_persona_user_id:x.persona_user_id});
const dbDeny=(p,code,pattern)=>assert.rejects(p,e=>e.code===code&&(!pattern||pattern.test(e.message)));
let n=0;async function test(name,fn){await fn();console.log('PASS|R37P_'+name);n++;}
// No wall-clock spoofing or generated approval used for authorized writes. A real positive load requires the existing fresh sealed fixture.
await test('APPROVAL_LOAD_EXACT',()=>withTx('persona-approval',async t=>assert.deepEqual(await t.loadReview(row.record.review_id),row.record)));
await test('APPROVAL_LOAD_UNSEALED_DENIED',()=>withTx('persona-approval',t=>dbDeny(()=>t.loadReview(unsealed.review_id),'P0002')));
await test('APPROVAL_LOAD_UNKNOWN_DENIED',()=>withTx('persona-approval',t=>dbDeny(()=>t.loadReview(randomUUID()),'P0002')));
await test('ALL_FOUR_TLS_AND_CAPABILITY_SHAPES',async()=>{for(const k of Object.keys(map))await withTx(k,async t=>{assert.equal(typeof t.rollback,'function');assert.equal(typeof t.close,'function');assert.equal(typeof t.commit,k.startsWith('persona-')?'function':'undefined');assert.equal(typeof t.loadReview,k==='persona-approval'?'function':'undefined');assert.equal(typeof t.reviewerSubject,k==='civilization-approval'?'function':'undefined');assert.equal(typeof t.record,k.startsWith('persona-')?'function':'undefined');});});
await test('REVIEW_WRONG_MFA_DENIED',()=>withTx('persona-review',t=>dbDeny(()=>t.check(row.record,'{}'),'42501',/R37B_PERSONA_AUTH_DENIED/)));
await test('APPROVAL_WRONG_MFA_DENIED',()=>withTx('persona-approval',t=>dbDeny(()=>t.check(arow.record,'{}'),'42501',/R37B_PERSONA_AUTH_DENIED/)));
await test('REVIEW_DIRECT_WRITE_INVALID_AUTH_DENIED',()=>withTx('persona-review',t=>dbDeny(()=>t.record(row.record,'{}'),'42501',/R37B_PERSONA_AUTH_DENIED/)));
await test('CIV_REVIEWER_SUBJECT_ACTIVE',()=>withTx('civilization-approval',async t=>assert.equal(await t.reviewerSubject(JSON.stringify(bFor(active))),active.binding_id)));
await test('CIV_REVIEWER_SUBJECT_REVOKED_DENIED',()=>withTx('civilization-approval',t=>dbDeny(()=>t.reviewerSubject(JSON.stringify(bFor(revoked))),'42501',/R37B_CIV_REVIEWER_DENIED/)));
await test('CIV_SUBJECT_INVALID_DENIED',async()=>{for(const k of ['civilization-review','civilization-approval'])await withTx(k,t=>dbDeny(()=>t.subject('0'.repeat(64),'{}'),'42501',/R37B_CIV_SUBJECT_DENIED/));});
await test('CROSS_ROLE_DIRECT_TABLE_AND_OWNER_DENIED',async()=>{for(const [k,fn,table,ownerRole] of [
 ['persona-review',`${sc}.private_load_sealed_review_v1(uuid)`,rt,'persona_applied_delivery_storage_owner_v1'],
 ['persona-approval',`${sc}.private_check_sealed_review_v1(bytea,jsonb)`,at,'persona_applied_delivery_storage_owner_v1'],
 ['civilization-review','civilization_auth.private_sealed_reviewer_subject_v1(jsonb)','civilization_auth.account','civilization_auth_owner'],
 ['civilization-approval','civilization_auth.private_sealed_review_subject_v1(text,jsonb)','civilization_auth.persona_identity_binding','civilization_auth_owner']]){
 await direct(k,async c=>assert.equal((await c.query("SELECT has_function_privilege(current_user,$1,'EXECUTE') AS ok",[fn])).rows[0].ok,false));
 await direct(k,c=>dbDeny(()=>c.query('SELECT * FROM '+table+' LIMIT 1'),'42501'));
 await direct(k,c=>dbDeny(()=>c.query('SET LOCAL ROLE '+ownerRole),'42501'));
 }});
await test('WRONG_LOGIN_ROLE_DENIED',async()=>{for(const [k,wrong] of [['persona-review','persona-approval'],['civilization-approval','civilization-review']])await assert.rejects(()=>createSealedPgPort(k,config(wrong),pg.Client).begin(),/R37B_PRIVATE_DB_DENIED/);});
assert.equal(n,12);console.log('R37P_PRIVATE_TLS_PASS='+n);console.log('R37P_AUTHORIZED_WRITE=NOT_RUN');
