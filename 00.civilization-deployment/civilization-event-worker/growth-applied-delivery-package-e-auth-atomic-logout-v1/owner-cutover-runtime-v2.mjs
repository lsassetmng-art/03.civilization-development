import {timingSafeEqual} from 'node:crypto';
import {createOwnerCutoverHttp} from '../growth-applied-delivery-package-e-auth-owner-cutover-v1/owner-cutover-http.mjs';
import {createEpochLifecyclePgPort,createEpochConsumePgPort} from '../growth-applied-delivery-package-e-auth-epoch-authority-v1/epoch-authority-pg.mjs';
import {createEpochCookieOwner} from '../growth-applied-delivery-package-e-auth-epoch-authority-v1/epoch-cookie-owner.mjs';
import {createOwnerSupportPgPort} from './owner-support-v2-pg.mjs';
import {createAtomicPasswordPgPort,createAtomicSignupPgPort,createAtomicOAuthPgPort,createAtomicRecoveryPgPort} from '../growth-applied-delivery-package-e-auth-atomic-owner-v1/atomic-owner-pg.mjs';
import {createAdmissionPgPort} from '../growth-applied-delivery-package-e-auth-coordination-v1/coordination-pg.mjs';
import {createOAuthFlowPgPort} from '../growth-applied-delivery-package-e-oauth-http-v1/flow-pg.mjs';
import {createEncryptedFlowStore} from '../growth-applied-delivery-package-e-oauth-http-v1/flow-store.mjs';
import {issueCivilizationIdentity} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/civilization-identity-issuer.mjs';
import {createLegalContentReader} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-legal-content.mjs';
const need=x=>{if(!x)throw Error('AUTH_OWNER_RUNTIME_HOLD')};
export function createOwnerCutoverRuntime({origin,providerConfig,db,Client,epochKey,ingressKey,oauthContextKey,passwordHmacKey,activeFlowKeyId,flowKeys,legalDirectory,handoffEnv,authorizeRecovery,ttlSeconds=3600,clock=()=>Math.floor(Date.now()/1000),fetcher=globalThis.fetch}){
 const names=['support','admission','lifecycle','password','signup','oauth','recovery','flow','epochConsumer'];need(db&&Object.keys(db).length===names.length&&names.every(n=>Object.hasOwn(db,n)&&db[n])&&typeof legalDirectory==='string'&&legalDirectory.startsWith('/')&&Array.isArray(flowKeys)&&typeof Client==='function');const configs=names.map(n=>db[n]),first=configs[0];
 need(configs.every(c=>c.host===first.host&&c.port===first.port&&c.database===first.database&&Buffer.from(c.ca).equals(Buffer.from(first.ca)))&&new Set(configs.map(c=>c.user)).size===configs.length&&new Set(configs.map(c=>c.password)).size===configs.length);
 const handoffKeys=['CIVILIZATION_AUTH_PERSONA_EXCHANGE_KEY','CIVILIZATION_AUTH_AIWORKER_EXCHANGE_KEY'].map(n=>handoffEnv?.[n]);need(handoffKeys.every(k=>typeof k==='string'&&/^[A-Za-z0-9_-]{43}$/.test(k)&&Buffer.from(k,'base64url').toString('base64url')===k));
 const keys=[epochKey,ingressKey,oauthContextKey,passwordHmacKey,...flowKeys.map(k=>k.key),...handoffKeys.map(k=>Buffer.from(k,'base64url'))];need(keys.every(k=>Buffer.isBuffer(k)&&k.length===32)&&keys.every((k,i)=>keys.slice(0,i).every(p=>!timingSafeEqual(k,p))));
 const support=createOwnerSupportPgPort(db.support,Client),admissionPort=createAdmissionPgPort(db.admission,Client),lifecycle=createEpochLifecyclePgPort(db.lifecycle,Client),passwordPort=createAtomicPasswordPgPort(db.password,Client),signupPort=createAtomicSignupPgPort(db.signup,Client),oauthPort=createAtomicOAuthPgPort(db.oauth,Client),recoveryPort=createAtomicRecoveryPgPort(db.recovery,Client),flowStore=createEncryptedFlowStore({port:createOAuthFlowPgPort(db.flow,Client),activeKeyId:activeFlowKeyId,keys:flowKeys,clock});
 const mutation=createOwnerCutoverHttp({origin,providerConfig,epochKey,ingressKey,oauthContextKey,passwordHmacKey,flowStore,lifecycle,passwordPort,signupPort,oauthPort,recoveryPort,repository:support.repository,issueIdentity:issueCivilizationIdentity,readLegalContent:createLegalContentReader({CIVILIZATION_AUTH_LEGAL_DIR:legalDirectory}),admissionPort,handoff:support.handoff,handoffEnv,authorizeRecovery,ttlSeconds,clock,fetcher});
 // Consumer has no approver credential. Only a separately authenticated private caller may invoke issue.
 const epochOwner=createEpochCookieOwner({origin,key:epochKey,clock,port:createEpochConsumePgPort(db.epochConsumer,Client)});
 return Object.freeze({publicHttp:Object.freeze({dispatch:mutation.dispatch}),privateOwner:Object.freeze({issueEpoch:epochOwner.issue,recover:mutation.recover})});
}
