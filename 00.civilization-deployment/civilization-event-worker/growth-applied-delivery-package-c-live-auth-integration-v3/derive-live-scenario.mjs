import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
const sha=x=>createHash('sha256').update(x).digest('hex');
const src=readFileSync(new URL('../growth-applied-delivery-package-c-owner-integration-v2/db-scenario.mjs',import.meta.url),'utf8');assert.equal(sha(src),'43dddb5201a4ff6f38deee3876a166842657e51a5054eabf9f9960969f796154');
const one=(s,a,b)=>{assert.equal(s.split(a).length,2,a);return s.replace(a,()=>b)};
let s=one(src,'export function createScenario(dep,start,lifetime=60){',`export function createLiveScenario(dep,start,lifetime,subjects){
const rolesForFixture=['consumer','recovery_authorizer','recovery_executor'];
assert(Array.isArray(subjects)&&subjects.length===3);
for(const [i,x] of subjects.entries()){
 assert.deepEqual(Object.keys(x).sort(),['key','party','role'].sort());assert.equal(x.role,rolesForFixture[i]);
 assert.equal(x.key.privateKey.type,'private');assert.equal(x.key.privateKey.asymmetricKeyType,'ed25519');assert.equal(fingerprint(x.key.publicKey),x.party.operation_key_sha256);
 assert.deepEqual(Object.keys(x.party).sort(),['binding_id','civilization_id','persona_user_id','appointment_id','operation_key_sha256','civilization_session_id','persona_session_id'].sort());
}
for(const field of Object.keys(subjects[0].party))assert.equal(new Set(subjects.map(x=>x.party[field])).size,3,field);
subjects=subjects.map(x=>({...x,party:Object.freeze({...x.party})}));`);
s=one(s,"const extra=Array.from({length:5},()=>generateKeyPairSync('ed25519'));","const extra=[generateKeyPairSync('ed25519'),generateKeyPairSync('ed25519'),...subjects.map(x=>x.key)];");
s=one(s,"const party=(i)=>({binding_id:randomUUID(),civilization_id:'C-'+i,persona_user_id:randomUUID(),appointment_id:randomUUID(),operation_key_sha256:fingerprint(extra[i].publicKey),civilization_session_id:randomUUID(),persona_session_id:randomUUID()});","const party=i=>{assert(Number.isInteger(i)&&i>=2&&i<=4);return {...subjects[i-2].party}};");
// No synthetic active() data may be obtained from this fixture. Actual authority is read through dedicated SQL.
const start=s.indexOf('function active(name,p,at=now)'),end=s.indexOf('\nfunction normalEnvelope',start);assert(start>0&&end>start);s=s.slice(0,start)+s.slice(end);s=one(s,'return {cfg,stage,chain,rec,records,pair,active,signChain,signForStorage,normalEnvelope,recoveryEnvelopes,party,noSession,pick,stages,kinds};','return {cfg,stage,chain,rec,records,pair,signChain,signForStorage,normalEnvelope,recoveryEnvelopes,party,noSession,pick,stages,kinds};');
s=one(s,'// Derived synthetic fixture only. Never a live authority or signer.','// Isolated fixture only: operation keys and identities originate in A/B enrollment and appointment fixture. Historical review/approval and observation signatures remain synthetic.');
const dest=new URL('live-scenario.mjs',import.meta.url);if(process.argv.includes('--check'))assert.equal(readFileSync(dest,'utf8'),s);else writeFileSync(dest,s);
