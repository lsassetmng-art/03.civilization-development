// A separate private recovery owner; no normal login/session/handoff issuance.
import {timingSafeEqual} from 'node:crypto';
import {createRecoveryHttp} from './recovery-http.mjs';
import {createRecoveryScopePgPort,createRecoveryScopeMaintenancePgPort} from './scope-pg.mjs';
import {createPasswordRecoveryApprovalPgPort,createPasswordRecoveryConsumePgPort} from '../growth-applied-delivery-package-e-auth-password-recovery-v1/password-recovery-pg.mjs';
import {createOAuthRecoveryApprovalPgPort,createOAuthRecoveryConsumePgPort} from '../growth-applied-delivery-package-e-auth-oauth-recovery-v1/oauth-recovery-pg.mjs';
import {createPublicUnissuedRecoveryPgPort} from './unissued-pg.mjs';
import {createAdmissionPgPort} from '../growth-applied-delivery-package-e-auth-coordination-v1/coordination-pg.mjs';
import {createOwnerSupportPgPort} from '../growth-applied-delivery-package-e-auth-atomic-logout-v1/owner-support-v2-pg.mjs';
import {createOAuthFlowPgPort} from '../growth-applied-delivery-package-e-oauth-http-v1/flow-pg.mjs';
import {createEncryptedFlowStore} from '../growth-applied-delivery-package-e-oauth-http-v1/flow-store.mjs';
const need=v=>{if(!v)throw Error('AUTH_RECOVERY_RUNTIME_HOLD')};
export async function createRecoveryRuntime({origin,epochKey,ingressKey,passwordHmacKey,recoveryContextKey,providerConfig,db,Client,activeFlowKeyId,flowKeys,clock=()=>Math.floor(Date.now()/1000),fetcher=globalThis.fetch}){
 const names=['support','admission','unissued','passwordApproval','passwordConsume','oauthApproval','oauthConsume','flow','scope'];
 need(db&&Object.getPrototypeOf(db)===Object.prototype&&Object.keys(db).length===names.length&&names.every(k=>Object.hasOwn(db,k)&&db[k])&&typeof Client==='function'&&Array.isArray(flowKeys)&&flowKeys.length>0);
 const c=names.map(k=>db[k]),first=c[0];need(c.every(x=>x.host===first.host&&x.port===first.port&&x.database===first.database&&Buffer.from(x.ca).equals(Buffer.from(first.ca)))&&new Set(c.map(x=>x.user)).size===c.length&&new Set(c.map(x=>x.password)).size===c.length);
 const keys=[epochKey,ingressKey,passwordHmacKey,recoveryContextKey,...flowKeys.map(k=>k.key)];need(keys.every(k=>Buffer.isBuffer(k)&&k.length===32)&&keys.every((k,i)=>keys.slice(0,i).every(p=>!timingSafeEqual(k,p))));
 const support=createOwnerSupportPgPort(db.support,Client),repository=Object.freeze(Object.fromEntries(['reserve','credential','denied'].map(n=>[n,support.repository[n].bind(support.repository)])));
 const http=await createRecoveryHttp({origin,epochKey,ingressKey,passwordHmacKey,recoveryContextKey,providerConfig,repository,passwordApproval:createPasswordRecoveryApprovalPgPort(db.passwordApproval,Client),passwordConsume:createPasswordRecoveryConsumePgPort(db.passwordConsume,Client),oauthApproval:createOAuthRecoveryApprovalPgPort(db.oauthApproval,Client),oauthConsume:createOAuthRecoveryConsumePgPort(db.oauthConsume,Client),unissuedPort:createPublicUnissuedRecoveryPgPort(db.unissued,Client),admissionPort:createAdmissionPgPort(db.admission,Client),scopePort:createRecoveryScopePgPort(db.scope,Client),flowStore:createEncryptedFlowStore({port:createOAuthFlowPgPort(db.flow,Client),activeKeyId:activeFlowKeyId,keys:flowKeys,clock}),clock,fetcher});
 return Object.freeze({publicHttp:http});
}
// Separate scheduler process; do not compose this into public recovery owner.
export const createRecoveryMaintenanceRuntime=({db,Client})=>createRecoveryScopeMaintenancePgPort(db,Client);
