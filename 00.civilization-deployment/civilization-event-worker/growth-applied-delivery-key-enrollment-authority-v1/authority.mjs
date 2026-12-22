// Pure independent management approval byte contract. No authority configuration, database or writer.
import {createHash,createPublicKey,verify} from 'node:crypto';
import {types} from 'node:util';
import {fields as enrollmentFields,versions as enrollmentVersions,signedBytes as enrollmentBytes} from '../growth-applied-delivery-key-enrollment-v1/enrollment.mjs';
const need=(v,c)=>{if(!v)throw Error('R37C_MANAGEMENT_'+c)};
const words=s=>Object.freeze(s.split(' '));
const sha=b=>createHash('sha256').update(b).digest('hex');
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const uid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const dep=x=>typeof x==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(x);
const epoch=x=>Number.isSafeInteger(x)&&x>0;
const text=x=>typeof x==='string'&&Buffer.byteLength(x)>0&&Buffer.byteLength(x)<=256&&x===x.trim()&&!/[\u0000-\u001f\u007f\ud800-\udfff]/u.test(x);
function exact(x,ks){need(x!==null&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length,'SHAPE');return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'),'SHAPE');return [k,d.value]})));}
const pick=(x,ks)=>Object.fromEntries(ks.map(k=>[k,x[k]]));
const identity=words('binding_id civilization_id persona_user_id');
const managerFields=Object.freeze([...identity,'civilization_session_id','persona_session_id','grant_id']);
const scopeValues=words('enroll revoke enroll_revoke');
const common=words('version deployment approval_id approval_set_id approval_set_version approval_set_sha256 issued_at expires_at');
const expectedFields=Object.freeze({enroll:Object.freeze(enrollmentFields.enrollment.slice(1,-4)),revoke:Object.freeze(enrollmentFields.revocation.slice(1,-4))});
const defs={root_initialize:words('root_version root_fingerprint public_key_base64 purpose'),root_rotate:words('root_version root_fingerprint public_key_base64 purpose prior_root_version prior_root_fingerprint prior_root_evidence_sha256'),root_retire:words('root_version root_fingerprint root_evidence_sha256 reason'),grant_issue:words('grant_id binding_id civilization_id persona_user_id scope valid_from_epoch valid_until_epoch'),grant_revoke:words('grant_id binding_id civilization_id persona_user_id grant_evidence_sha256 reason'),operation_issue:words('operation_ref kind expected manager grant_evidence_sha256 root_version root_fingerprint valid_from_epoch valid_until_epoch'),operation_cancel:words('operation_ref kind operation_evidence_sha256 manager subject reason')};
export const versions=Object.freeze(Object.fromEntries(Object.keys(defs).map(k=>[k,'persona-r37c-management-'+k.replaceAll('_','-')+'-v1'])));
export const fields=Object.freeze(Object.fromEntries(Object.keys(defs).map(k=>[k,Object.freeze([...common,...defs[k]])])));
function pub(s){need(typeof s==='string'&&/^[A-Za-z0-9+/]{59}=$/.test(s),'KEY');const raw=Buffer.from(s,'base64');need(raw.length===44&&raw.toString('base64')===s,'KEY');const k=createPublicKey({key:raw,type:'spki',format:'der'});need(k.asymmetricKeyType==='ed25519'&&k.export({type:'spki',format:'der'}).equals(raw),'KEY');return {key:k,fp:sha(raw)};}
function person(x,ks=identity){const b=exact(x,ks);need(uid(b.binding_id)&&text(b.civilization_id)&&uid(b.persona_user_id),'IDENTITY');if(ks===managerFields)need(uid(b.civilization_session_id)&&uid(b.persona_session_id)&&uid(b.grant_id),'MANAGER');return b;}
function independent(a,b){need(identity.every(k=>a[k]!==b[k]),'INDEPENDENCE');}
function period(from,until){need(epoch(from)&&epoch(until)&&from<until,'PERIOD');}
function payload(kind,input){need(typeof kind==='string'&&Object.hasOwn(fields,kind),'DOMAIN');const b=exact(input,fields[kind]);need(b.version===versions[kind]&&dep(b.deployment)&&uid(b.approval_id)&&uid(b.approval_set_id)&&epoch(b.approval_set_version)&&hex(b.approval_set_sha256),'CONTEXT');period(b.issued_at,b.expires_at);need(b.expires_at-b.issued_at<=120,'TIME');
 if(kind.startsWith('root_')){need(epoch(b.root_version)&&hex(b.root_fingerprint),'ROOT');if(kind==='root_initialize'||kind==='root_rotate'){need(b.purpose==='r37c_key_enrollment_authority'&&pub(b.public_key_base64).fp===b.root_fingerprint,'ROOT');if(kind==='root_initialize')need(b.root_version===1,'ROOT');else need(epoch(b.prior_root_version)&&b.root_version===b.prior_root_version+1&&hex(b.prior_root_fingerprint)&&b.root_fingerprint!==b.prior_root_fingerprint&&hex(b.prior_root_evidence_sha256),'PREDECESSOR');}else need(hex(b.root_evidence_sha256)&&text(b.reason),'RETIRE');}
 if(kind.startsWith('grant_')){person(pick(b,identity));need(uid(b.grant_id)&&b.grant_id!==b.approval_id,'GRANT');if(kind==='grant_issue'){need(scopeValues.includes(b.scope),'SCOPE');period(b.valid_from_epoch,b.valid_until_epoch);}else need(hex(b.grant_evidence_sha256)&&text(b.reason),'REVOKE');}
 if(kind.startsWith('operation_')){need(uid(b.operation_ref)&&b.operation_ref!==b.approval_id&&['enroll','revoke'].includes(b.kind),'OPERATION');const manager=person(b.manager,managerFields);need(![b.approval_id,b.operation_ref].includes(manager.grant_id),'ID_REUSE');
  if(kind==='operation_issue'){need(epoch(b.root_version)&&hex(b.root_fingerprint)&&hex(b.grant_evidence_sha256),'ROOT_GRANT');period(b.valid_from_epoch,b.valid_until_epoch);const expected=exact(b.expected,expectedFields[b.kind]);need(expected.deployment===b.deployment&&expected.management_operation_id===b.operation_ref,'EXPECTED');const ek=b.kind==='enroll'?'enrollment':'revocation';enrollmentBytes(ek,{version:enrollmentVersions[ek],...expected,root_version:b.root_version,root_fingerprint:b.root_fingerprint,issued_at:b.issued_at,expires_at:b.expires_at});need(![b.approval_id,manager.grant_id].includes(expected.key_binding_id)&&![b.approval_id,manager.grant_id].includes(b.kind==='enroll'?expected.enrollment_id:expected.revocation_id),'ID_REUSE');independent(manager,person(pick(expected,identity)));return Object.freeze({...b,expected,manager});}
  const subject=person(b.subject);independent(manager,subject);need(hex(b.operation_evidence_sha256)&&text(b.reason),'CANCEL');return Object.freeze({...b,manager,subject});}
 return b;
}
function vector(kind,b){return fields[kind].map(k=>k==='expected'?expectedFields[b.kind].map(f=>b.expected[f]):k==='manager'?managerFields.map(f=>b.manager[f]):k==='subject'?identity.map(f=>b.subject[f]):b[k]);}
export function approvalBytes(kind,input){const b=payload(kind,input);return Buffer.concat([Buffer.from(versions[kind]+'\0'),Buffer.from(JSON.stringify(vector(kind,b)))]);}
const approverFields=Object.freeze([...identity,'public_key_base64','fingerprint']);
const policyFields=words('deployment approval_set_id approval_set_version active approver_a approver_b');
function policy(input){const p=exact(input,policyFields);need(dep(p.deployment)&&uid(p.approval_set_id)&&epoch(p.approval_set_version)&&p.active===true,'POLICY');const a=exact(p.approver_a,approverFields),b=exact(p.approver_b,approverFields);person(pick(a,identity));person(pick(b,identity));independent(a,b);const ka=pub(a.public_key_base64),kb=pub(b.public_key_base64);need(a.fingerprint===ka.fp&&b.fingerprint===kb.fp&&ka.fp!==kb.fp,'KEY');const digest=sha(Buffer.concat([Buffer.from('persona-r37c-management-approval-set-v1\0'),Buffer.from(JSON.stringify([p.deployment,p.approval_set_id,p.approval_set_version,...[a,b].map(x=>approverFields.map(k=>x[k]))]))]));return {p,a,b,ka:ka.key,kb:kb.key,digest};}
export const approvalSetDigest=config=>policy(config).digest;
function signature(s,raw,key){need(typeof s==='string'&&/^[A-Za-z0-9_-]{86}$/.test(s),'SIGNATURE');const v=Buffer.from(s,'base64url');need(v.length===64&&v.toString('base64url')===s&&verify(null,raw,key,v),'SIGNATURE');return v;}
// expected is independently authorized, full immutable approval body; config is trusted independent policy.
// Current root/grant/operation existence, lock, approval-set authenticity and single use are external gates.
export function verifyManagementApproval(kind,envelope,expected,config,now){
 const e=exact(envelope,words('body signature_a signature_b')),b=payload(kind,e.body),p=policy(config),raw=approvalBytes(kind,b);need(raw.equals(approvalBytes(kind,expected)),'EXPECTED');need(epoch(now)&&b.issued_at<=now&&now<b.expires_at,'TIME');need(b.deployment===p.p.deployment&&b.approval_set_id===p.p.approval_set_id&&b.approval_set_version===p.p.approval_set_version&&b.approval_set_sha256===p.digest,'POLICY');
 for(const a of [p.a,p.b]){for(const fp of [b.root_fingerprint,b.prior_root_fingerprint,b.expected?.spki_sha256])need(fp!==a.fingerprint,'KEY_INDEPENDENCE');if(kind.startsWith('grant_'))independent(a,b);if(kind.startsWith('operation_')){independent(a,b.manager);independent(a,kind==='operation_issue'?b.expected:b.subject);}}
 if(kind==='grant_issue'||kind==='operation_issue')need(b.valid_from_epoch<=now&&now<b.valid_until_epoch,'VALIDITY');
 const a=signature(e.signature_a,raw,p.ka),z=signature(e.signature_b,raw,p.kb);need(!a.equals(z),'SIGNATURE');return Object.freeze({body:b,canonical_bytes_hex:raw.toString('hex'),signature_a_hex:a.toString('hex'),signature_b_hex:z.toString('hex'),evidence_sha256:sha(Buffer.concat([Buffer.from('persona-r37c-management-evidence-v1\0'),raw,a,z])),release:false,execution_authorized:false,configuration_authorized:false});
}
