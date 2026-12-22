// Owner storage sub-port. Trusted composition only. No connection/commit or authority grant.
import {isDeepStrictEqual,types} from 'node:util';
const deny=()=>Error('R37C_REGISTRY_STORAGE_PORT_DENIED');
const need=x=>{if(!x)throw deny()};
const uuid=x=>{need(typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000');return x};
const hex=(x,max,exact=false)=>{need(typeof x==='string'&&x.length>0&&x.length%2===0&&x.length<=max*2&&(!exact||x.length===max*2)&&/^[0-9a-f]+$/.test(x));return Buffer.from(x,'hex')};
const exact=(x,ks)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length&&ks.every(k=>{const d=Object.getOwnPropertyDescriptor(x,k);return d?.enumerable&&Object.hasOwn(d,'value')}));return x};
const publicKey=x=>{need(typeof x==='string'&&x.length===60&&/^[A-Za-z0-9+/]{59}=$/.test(x));const b=Buffer.from(x,'base64');need(b.length===44&&b.toString('base64')===x&&b.subarray(0,12).toString('hex')==='302a300506032b6570032100');return x};
const owner="(current_user='persona_r37c_key_storage_owner_v1' AND current_setting('transaction_isolation')='read committed')";
const meta=" , pg_catalog.pg_backend_pid() AS pid, pg_catalog.pg_current_xact_id()::text AS xid, "+owner+" AS owner_ok";
// CASE gates the volatile storage call itself, not just its returned identity.
const guard=(n)=>owner+" AND pg_catalog.pg_backend_pid()=$"+n+"::integer AND pg_catalog.pg_current_xact_id()::text=$"+(n+1)+"::text";
const guarded=(expr,n)=>"SELECT CASE WHEN "+guard(n)+" THEN "+expr+" ELSE NULL END AS value"+meta;
const lockSQL="SELECT CASE WHEN "+owner+" THEN (SELECT true FROM (SELECT pg_catalog.pg_advisory_xact_lock(12400421002::bigint)) AS l) ELSE false END AS value"+meta;
const sql=Object.freeze({enroll:guarded('persona_r37c_keys.store_verified_enrollment($1::bytea,$2::bytea,$3::bytea,$4::bytea,$5::text)::text',6),revoke:guarded('persona_r37c_keys.store_verified_revocation($1::bytea,$2::bytea)::text',3),read:guarded('persona_r37c_keys.read_storage_evidence_v1($1::text,$2::uuid)',3),fresh:guarded('persona_r37c_keys.require_storage_fresh_v1($1::text,$2::uuid)',3)});
const common=['kind','key_binding_id','signing_key_id','authorization_id','management_operation_id','root_version','root_fingerprint','signed_sha256','proof_sha256','enrollment_evidence_sha256','spki_sha256','purpose','role_code','binding_id','civilization_id','persona_user_id','registry_enabled','registry_active','registry_revoked','binding_revoked','registry_revocation_exists'];
function evidence(v,kind,id,binding){
 exact(v,[...common,...(kind==='enroll'?['valid_from_epoch','valid_until_epoch']:[])]);need(v.kind===kind&&v.authorization_id===id&&v.key_binding_id===binding);
 for(const k of ['authorization_id','key_binding_id','management_operation_id','binding_id','persona_user_id'])uuid(v[k]);
 need(typeof v.signing_key_id==='string'&&v.signing_key_id.startsWith('r37c-v4:'));uuid(v.signing_key_id.slice(8));
 for(const k of ['root_fingerprint','signed_sha256','enrollment_evidence_sha256','spki_sha256'])hex(v[k],32,true);
 need(Number.isSafeInteger(v.root_version)&&v.root_version>0&&typeof v.civilization_id==='string'&&Buffer.byteLength(v.civilization_id)>0&&Buffer.byteLength(v.civilization_id)<=256);
 need((v.purpose==='appointment_management'&&v.role_code==='appointment_admin')||(v.purpose==='execution_operation'&&['applied_delivery_consumer','applied_delivery_recovery_authorizer','applied_delivery_recovery_executor'].includes(v.role_code)));
 const en=kind==='enroll';if(en){hex(v.proof_sha256,32,true);need(Number.isSafeInteger(v.valid_from_epoch)&&v.valid_from_epoch>0&&Number.isSafeInteger(v.valid_until_epoch)&&v.valid_until_epoch>v.valid_from_epoch)}else need(v.proof_sha256===null);
 need(v.registry_enabled===en&&v.registry_active===en&&v.registry_revoked===!en&&v.binding_revoked===!en&&v.registry_revocation_exists===!en);
 return Object.freeze({...v});
}
// query must be the already-open, authenticated, dedicated Persona TX's bound query method.
// This sub-port never starts a transaction, opens a connection, sets role, commits, or supplies manager/root evidence.
export function bindRegistryStorage(kind,query){
 need((kind==='enroll'||kind==='revoke')&&typeof query==='function');let failed=false,busy=false,identity=null,binding=null,authorization=null,last=null,ready=false;
 const invoke=async fn=>{if(failed||busy||ready){failed=true;throw deny()}busy=true;try{const v=await fn();need(!failed);return v}catch{failed=true;throw deny()}finally{busy=false}};
 async function call(q,params=[]){const r=await query(q,identity?[...params,identity.pid,identity.xid]:params);need(Array.isArray(r?.rows)&&r.rows.length===1);const v=exact(r.rows[0],['value','pid','xid','owner_ok']);need(v.owner_ok===true&&Number.isInteger(v.pid)&&v.pid>0&&typeof v.xid==='string'&&/^[1-9][0-9]*$/.test(v.xid));if(identity)need(v.pid===identity.pid&&v.xid===identity.xid);else identity={pid:v.pid,xid:v.xid};return v.value}
 const tx={lockLifecycle:()=>invoke(async()=>{need(identity===null);need(await call(lockSQL)===true);return true}),readStoredEvidence:id=>invoke(async()=>{need(identity&&binding);uuid(id);need(authorization===null||authorization===id);const v=evidence(await call(sql.read,[kind,id]),kind,id,binding);if(last)need(isDeepStrictEqual(v,last));authorization=id;last=v;return v}),assertStorageReady:()=>invoke(async()=>{need(identity&&binding&&authorization&&last);const v=evidence(await call(sql.fresh,[kind,authorization]),kind,authorization,binding);need(isDeepStrictEqual(v,last));ready=true;return true})};
 if(kind==='enroll')tx.storeEnrollment=v=>invoke(async()=>{need(identity&&!binding);exact(v,['canonical_bytes_hex','signature_hex','proof_bytes_hex','proof_signature_hex','public_key_base64']);binding=uuid(await call(sql.enroll,[hex(v.canonical_bytes_hex,16384),hex(v.signature_hex,64,true),hex(v.proof_bytes_hex,16384),hex(v.proof_signature_hex,64,true),publicKey(v.public_key_base64)]));return binding});
 else tx.storeRevocation=v=>invoke(async()=>{need(identity&&!binding);exact(v,['canonical_bytes_hex','signature_hex']);binding=uuid(await call(sql.revoke,[hex(v.canonical_bytes_hex,16384),hex(v.signature_hex,64,true)]));return binding});
 return Object.freeze(tx);
}
