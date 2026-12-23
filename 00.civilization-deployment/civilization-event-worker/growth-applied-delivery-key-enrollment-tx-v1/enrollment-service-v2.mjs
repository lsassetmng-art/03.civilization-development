// Trusted composition root only: no HTTP route, DB credentials, root configuration or role grant.
import {types,isDeepStrictEqual} from 'node:util';
import {verifyEnrollment,verifyRevocation} from '../growth-applied-delivery-key-enrollment-v1/enrollment.mjs';
const deny=()=>Error('R37C_ENROLLMENT_SERVICE_DENIED');
const need=x=>{if(!x)throw deny()};
const uid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const text=(x,n)=>typeof x==='string'&&Buffer.byteLength(x)>0&&Buffer.byteLength(x)<=n;
function plain(x,d=0){need(d<8);if(x===null||typeof x==='boolean')return x;if(typeof x==='string'){need(Buffer.byteLength(x)<=16384);return x}if(typeof x==='number'){need(Number.isSafeInteger(x));return x}need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length<=40);return Object.freeze(Object.fromEntries(Reflect.ownKeys(x).map(k=>{need(typeof k==='string');const a=Object.getOwnPropertyDescriptor(x,k);need(a?.enumerable&&Object.hasOwn(a,'value'));return [k,plain(a.value,d+1)]})));}
function exact(x,ks){const v=plain(x);need(v&&typeof v==='object'&&Object.keys(v).length===ks.length&&ks.every(k=>Object.hasOwn(v,k)));return v}
const eq=(a,b)=>need(isDeepStrictEqual(plain(a),b));
const methods=(o,ks)=>need(o&&ks.every(k=>typeof o[k]==='function'));
const managerFields=['binding_id','civilization_id','persona_user_id','civilization_session_id','persona_session_id','grant_id'];
const subjectFields=['binding_id','civilization_id','persona_user_id'];
const pick=(x,ks)=>Object.freeze(Object.fromEntries(ks.map(k=>[k,x[k]])));
const flags=Object.freeze({release:false,execution_authorized:false,dispatch_resume:false,clearance:false});
function make(kind,{deployment,authVerifier,personaDb,civilizationDb,clock=()=>Math.floor(Date.now()/1000)}={}){
 need(typeof deployment==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(deployment)&&typeof clock==='function');
 methods(authVerifier,['verifyAccessToken']);methods(personaDb,['begin']);methods(civilizationDb,['begin']);
 const enrollment=kind==='enroll';
 return Object.freeze({async run(input){
  let p,c,commitSent=false,committed=false,cleanup=true,rollback=true,evidence,receipt;
  try{
   const x=exact(input,['authorization','accessToken','handoffRef','operationRef',...(enrollment?['proof','publicKeyBase64']:[])]);
   need(text(x.accessToken,16384)&&hex(x.handoffRef)&&uid(x.operationRef));
   // Auth response is independent from the request and never logged/returned.
   const claims=async()=>{const a=exact(await authVerifier.verifyAccessToken(x.accessToken),['sub','session_id','aal']);need(uid(a.sub)&&uid(a.session_id)&&a.aal==='aal2');return a};
   const first=await claims();
   p=await personaDb.begin();methods(p,['lockLifecycle','readOperation','readRoot','checkManager','readStoredEvidence','assertReady','commit','rollback','close',enrollment?'storeEnrollment':'storeRevocation']);
   need(await p.lockLifecycle()===true); // exact key lifecycle xact lock, before any binding/appointment lock
   const context=async()=>{
    const o=exact(await p.readOperation(x.operationRef),['operation_ref','kind','expected','manager']);
    need(o.operation_ref===x.operationRef&&o.kind===kind&&o.expected.deployment===deployment&&o.expected.management_operation_id===x.operationRef);
    const m=exact(o.manager,managerFields);need(managerFields.filter(k=>k!=='civilization_id').every(k=>uid(m[k]))&&text(m.civilization_id,256));
    need(m.persona_user_id===first.sub&&m.persona_session_id===first.session_id);
    // Current binding, grant, and management operation must be held by the trusted port through commit.
    const root=exact(await p.readRoot(deployment),['deployment','root_version','root_fingerprint','public_key_base64','active']);
    need(root.deployment===deployment&&root.active===true);
    const v=enrollment?verifyEnrollment(x.authorization,x.proof,x.publicKeyBase64,o.expected,root,clock()):verifyRevocation(x.authorization,o.expected,root,clock());
    return {operation:o,root,verified:v};
   };
   const initial=await context();const m=initial.operation.manager;const b=enrollment?initial.verified.enrollment.body:initial.verified.body;
   const checkManager=async a=>{eq(a,first);eq(await p.checkManager(x.operationRef,a),m)};
   await checkManager(first);
   c=await civilizationDb.begin();methods(c,['actor','target','rollback','close']);
   const subjects=async()=>{eq(await c.actor(x.handoffRef,pick(m,managerFields.filter(k=>k!=='grant_id'))),pick(m,managerFields.filter(k=>k!=='grant_id')));eq(await c.target(pick(b,subjectFields)),pick(b,subjectFields))};
   await subjects();eq(await context(),initial);await checkManager(await claims());
   const v=initial.verified;
   const writeArgs=enrollment?Object.freeze({canonical_bytes_hex:v.enrollment.canonical_bytes_hex,signature_hex:v.enrollment.signature_hex,proof_bytes_hex:v.possession.canonical_bytes_hex,proof_signature_hex:v.possession.signature_hex,public_key_base64:x.publicKeyBase64}):Object.freeze({canonical_bytes_hex:v.canonical_bytes_hex,signature_hex:v.signature_hex});
   // Exact readback shape from authoritative rows, not a reconstructed request echo.
   evidence=Object.freeze({kind,key_binding_id:b.key_binding_id,signing_key_id:b.signing_key_id,authorization_id:enrollment?b.enrollment_id:b.revocation_id,management_operation_id:b.management_operation_id,root_version:b.root_version,root_fingerprint:b.root_fingerprint,signed_sha256:enrollment?v.enrollment.signed_sha256:v.signed_sha256,proof_sha256:enrollment?v.possession.signed_sha256:null,enrollment_evidence_sha256:enrollment?v.enrollment_evidence_sha256:b.enrollment_evidence_sha256,spki_sha256:b.spki_sha256,purpose:b.purpose,role_code:b.role_code,...pick(b,subjectFields),...(enrollment?{valid_from_epoch:b.valid_from_epoch,valid_until_epoch:b.valid_until_epoch}:{}),registry_enabled:enrollment,registry_active:enrollment,registry_revoked:!enrollment,binding_revoked:!enrollment,registry_revocation_exists:!enrollment});
   need(await (enrollment?p.storeEnrollment(writeArgs):p.storeRevocation(writeArgs))===b.key_binding_id);
   eq(await p.readStoredEvidence(evidence.authorization_id),evidence);
   await subjects();await checkManager(await claims());eq(await context(),initial);
   eq(await p.readStoredEvidence(evidence.authorization_id),evidence);
   // Final local freshness check; port must enforce locks/root/session and SQL-time checks.
   eq(enrollment?verifyEnrollment(x.authorization,x.proof,x.publicKeyBase64,initial.operation.expected,initial.root,clock()):verifyRevocation(x.authorization,initial.operation.expected,initial.root,clock()),v);
   // A rejected readiness check is a known pre-COMMIT failure and must roll back.
   need(await p.assertReady()===true);
   commitSent=true;need(await p.commit()==='COMMIT');committed=true;
   receipt=pick(evidence,['kind','key_binding_id','signing_key_id','authorization_id','management_operation_id','signed_sha256','enrollment_evidence_sha256']);
  }catch{/* Do not expose credentials, signed bodies or raw error details. */}
  finally{
   if(p&&!commitSent){try{if(await p.rollback()!=='ROLLBACK')rollback=false}catch{rollback=false}}
   if(c){try{if(await c.rollback()!=='ROLLBACK')cleanup=false}catch{cleanup=false}try{if(await c.close()!==true)cleanup=false}catch{cleanup=false}}
   if(p){try{if(await p.close()!==true)cleanup=false}catch{cleanup=false}}
  }
  const status=committed?'COMMITTED':commitSent?'COMMIT_UNKNOWN':!rollback||!cleanup?'CLEANUP_UNCONFIRMED':'REJECTED';
  return Object.freeze({status,receipt:committed?receipt:null,cleanup_confirmed:cleanup&&rollback,retry_allowed:false,...flags});
 }});
}
export const createEnrollmentService=ports=>make('enroll',ports);
export const createRevocationService=ports=>make('revoke',ports);
