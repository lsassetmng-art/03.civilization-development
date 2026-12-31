import {timingSafeEqual} from 'node:crypto';
import {createOwnerMutationHttp} from './owner-mutation-http.mjs';
import {createOwnerSupportPgPort} from './owner-support-pg.mjs';
import {createAtomicLifecyclePgPort,createAtomicPasswordPgPort,createAtomicSignupPgPort,createAtomicOAuthPgPort,createAtomicRecoveryPgPort} from '../growth-applied-delivery-package-e-auth-atomic-owner-v1/atomic-owner-pg.mjs';
import {createAdmissionPgPort} from '../growth-applied-delivery-package-e-auth-coordination-v1/coordination-pg.mjs';
import {createOAuthFlowPgPort} from '../growth-applied-delivery-package-e-oauth-http-v1/flow-pg.mjs';
import {createEncryptedFlowStore} from '../growth-applied-delivery-package-e-oauth-http-v1/flow-store.mjs';
import {issueCivilizationIdentity} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/civilization-identity-issuer.mjs';
import {createLegalContentReader} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-legal-content.mjs';
const need=x=>{if(!x)throw Error('AUTH_OWNER_RUNTIME_HOLD')};
export function createOwnerMutationRuntime({origin,providerConfig,db,Client,epochKey,ingressKey,oauthContextKey,passwordHmacKey,activeFlowKeyId,flowKeys,legalDirectory,authorizeBootstrap,authorizeRecovery,ttlSeconds=3600,clock=()=>Math.floor(Date.now()/1000),fetcher=globalThis.fetch}){
 const names=['support','admission','lifecycle','password','signup','oauth','recovery','flow'];need(db&&Object.keys(db).length===names.length&&names.every(n=>Object.hasOwn(db,n)&&db[n])&&typeof legalDirectory==='string'&&legalDirectory.startsWith('/')&&Array.isArray(flowKeys)&&typeof Client==='function');const configs=names.map(n=>db[n]),first=configs[0];
 need(configs.every(c=>c.host===first.host&&c.port===first.port&&c.database===first.database&&Buffer.from(c.ca).equals(Buffer.from(first.ca)))&&new Set(configs.map(c=>c.user)).size===configs.length&&new Set(configs.map(c=>c.password)).size===configs.length);
 const keys=[epochKey,ingressKey,oauthContextKey,passwordHmacKey,...flowKeys.map(k=>k.key)];need(keys.every(k=>Buffer.isBuffer(k)&&k.length===32)&&keys.every((k,i)=>keys.slice(0,i).every(p=>!timingSafeEqual(k,p))));
 const support=createOwnerSupportPgPort(db.support,Client),admissionPort=createAdmissionPgPort(db.admission,Client),lifecycle=createAtomicLifecyclePgPort(db.lifecycle,Client),passwordPort=createAtomicPasswordPgPort(db.password,Client),signupPort=createAtomicSignupPgPort(db.signup,Client),oauthPort=createAtomicOAuthPgPort(db.oauth,Client),recoveryPort=createAtomicRecoveryPgPort(db.recovery,Client),flowStore=createEncryptedFlowStore({port:createOAuthFlowPgPort(db.flow,Client),activeKeyId:activeFlowKeyId,keys:flowKeys,clock});
 const mutation=createOwnerMutationHttp({origin,providerConfig,epochKey,ingressKey,oauthContextKey,passwordHmacKey,flowStore,lifecycle,passwordPort,signupPort,oauthPort,recoveryPort,repository:support.repository,issueIdentity:issueCivilizationIdentity,readLegalContent:createLegalContentReader({CIVILIZATION_AUTH_LEGAL_DIR:legalDirectory}),admissionPort,authorizeBootstrap,authorizeRecovery,ttlSeconds,clock,fetcher});
 // No HTTP server or public bootstrap/recovery is started here. Existing session/handoff route owner must wire separately.
 return Object.freeze({mutation,handoff:support.handoff,sessionRepository:Object.freeze({resolve:support.repository.resolve,revoke:support.repository.revoke})});
}
