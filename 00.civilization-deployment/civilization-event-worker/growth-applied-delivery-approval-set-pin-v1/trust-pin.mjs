// Offline release pin contract. Inputs pin/current must be read from separately trusted
// control plane and durable high-water state; this module cannot establish that trust.
// No persistence, activation, key generation, or runtime grants.
import {createHash} from 'node:crypto';
import {types} from 'node:util';
import {approvalSetDigest,verifyManagementApproval} from '../growth-applied-delivery-key-enrollment-authority-v1/authority.mjs';
const fail=()=>Error('R37C_TRUST_PIN_DENIED');
const need=x=>{if(!x)throw fail()};
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const uid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const dep=x=>typeof x==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(x);
const pos=x=>Number.isSafeInteger(x)&&x>0;
const words=s=>Object.freeze(s.split(' '));
function exact(x,ks){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})));}
const domain='persona-r37c-approval-set-release-manifest-v1';
const keys=words('version deployment approval_set_id approval_set_version approval_set_sha256 prior_manifest_sha256 approved_change_sha256 valid_from_epoch valid_until_epoch');
const pk=words('deployment approval_set_id approval_set_version manifest_sha256 enabled');
const ck=words('deployment approval_set_id approval_set_version active approver_a approver_b');
const ak=words('binding_id civilization_id persona_user_id public_key_base64 fingerprint');
const ids=words('deployment approval_set_id approval_set_version');
function same(a,b,ks){return ks.every(k=>a[k]===b[k])}
function manifest(x){const m=exact(x,keys);need(m.version===domain&&dep(m.deployment)&&uid(m.approval_set_id)&&pos(m.approval_set_version)&&hex(m.approval_set_sha256)&&hex(m.approved_change_sha256)&&pos(m.valid_from_epoch)&&pos(m.valid_until_epoch)&&m.valid_from_epoch<m.valid_until_epoch);need(m.approval_set_version===1?m.prior_manifest_sha256===null:hex(m.prior_manifest_sha256));return m;}
function pin(x){const p=exact(x,pk);need(dep(p.deployment)&&uid(p.approval_set_id)&&pos(p.approval_set_version)&&hex(p.manifest_sha256)&&typeof p.enabled==='boolean');return p;}
function policy(x){const p=exact(x,ck);const c=Object.freeze({...p,approver_a:exact(p.approver_a,ak),approver_b:exact(p.approver_b,ak)});return {c,digest:approvalSetDigest(c)};}
export function manifestDigest(input){const m=manifest(input);return createHash('sha256').update(Buffer.from(domain+'\0')).update(Buffer.from(JSON.stringify(keys.map(k=>m[k])))).digest('hex');}
export function bindCurrentApprovalSet(input,config,trustedPin,now){const m=manifest(input),p=pin(trustedPin),{c,digest}=policy(config);need(pos(now)&&p.enabled&&same(m,p,ids)&&same(m,c,ids)&&m.approval_set_sha256===digest&&manifestDigest(m)===p.manifest_sha256&&m.valid_from_epoch<=now&&now<m.valid_until_epoch);return Object.freeze({manifest:m,policy:c,manifest_sha256:p.manifest_sha256,configuration_authorized:false,execution_authorized:false,release:false});}
// `current` is independent durable current state, not a prior manifest supplied by the requester.
// null is permitted only for the externally verified empty-store bootstrap path.
// This is a candidate check, never a CAS, write or permission to activate.
export function verifyApprovalSetTransition(input,config,approvedNextPin,current,now){const r=bindCurrentApprovalSet(input,config,approvedNextPin,now),m=r.manifest;if(current===null){need(m.approval_set_version===1&&m.prior_manifest_sha256===null);}else{const old=pin(current);need(same(m,old,ids.slice(0,2))&&Number.isSafeInteger(old.approval_set_version+1)&&m.approval_set_version===old.approval_set_version+1&&m.prior_manifest_sha256===old.manifest_sha256&&r.manifest_sha256!==old.manifest_sha256);}return r;}
// Verify signed evidence using the already fixed contract; the approval window must fit
// inside the trusted policy release period. Read a fresh pin before each check and commit.
export function verifyPinnedManagementApproval(kind,envelope,expected,input,config,trustedPin,now){const r=bindCurrentApprovalSet(input,config,trustedPin,now);const v=verifyManagementApproval(kind,envelope,expected,r.policy,now);need(v.body.issued_at>=r.manifest.valid_from_epoch&&v.body.expires_at<=r.manifest.valid_until_epoch);return Object.freeze({...v,manifest_sha256:r.manifest_sha256});}
