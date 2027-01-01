import {timingSafeEqual} from 'node:crypto';
import {createOwnerCutoverHttpV3} from './owner-cutover-http-v3.mjs';
import {createDeliveryAckPgPort,createUnissuedRecoveryPgPort} from '../growth-applied-delivery-package-e-auth-account-fence-v1/account-fence-pg.mjs';
import {createBrowserEpoch,cookieValue,EPOCH_COOKIE} from '../growth-applied-delivery-package-e-auth-owner-http-v1/browser-epoch.mjs';
import {createEpochLifecyclePgPort,createEpochConsumePgPort} from '../growth-applied-delivery-package-e-auth-epoch-authority-v1/epoch-authority-pg.mjs';
import {createEpochCookieOwner} from '../growth-applied-delivery-package-e-auth-epoch-authority-v1/epoch-cookie-owner.mjs';
import {createOwnerSupportPgPort} from '../growth-applied-delivery-package-e-auth-atomic-logout-v1/owner-support-v2-pg.mjs';
import {createAtomicPasswordPgPort,createAtomicSignupPgPort,createAtomicOAuthPgPort} from '../growth-applied-delivery-package-e-auth-atomic-owner-v1/atomic-owner-pg.mjs';
import {createAdmissionPgPort} from '../growth-applied-delivery-package-e-auth-coordination-v1/coordination-pg.mjs';
import {createOAuthFlowPgPort} from '../growth-applied-delivery-package-e-oauth-http-v1/flow-pg.mjs';
import {createEncryptedFlowStore} from '../growth-applied-delivery-package-e-oauth-http-v1/flow-store.mjs';
import {issueCivilizationIdentity} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/civilization-identity-issuer.mjs';
import {createLegalContentReader} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-legal-content.mjs';
const need=x=>{if(!x)throw Error('AUTH_OWNER_RUNTIME_HOLD')};
export function createOwnerCutoverRuntimeV3({origin,providerConfig,db,Client,epochKey,ingressKey,oauthContextKey,passwordHmacKey,activeFlowKeyId,flowKeys,legalDirectory,handoffEnv,authorizeRecovery,ttlSeconds=3600,clock=()=>Math.floor(Date.now()/1000),fetcher=globalThis.fetch}){
 const names=['support','admission','lifecycle','password','signup','oauth','recovery','flow','epochConsumer','deliveryAck'];need(db&&Object.keys(db).length===names.length&&names.every(n=>Object.hasOwn(db,n)&&db[n])&&typeof legalDirectory==='string'&&legalDirectory.startsWith('/')&&Array.isArray(flowKeys)&&typeof Client==='function');const configs=names.map(n=>db[n]),first=configs[0];
 need(configs.every(c=>c.host===first.host&&c.port===first.port&&c.database===first.database&&Buffer.from(c.ca).equals(Buffer.from(first.ca)))&&new Set(configs.map(c=>c.user)).size===configs.length&&new Set(configs.map(c=>c.password)).size===configs.length);
 const handoffKeys=['CIVILIZATION_AUTH_PERSONA_EXCHANGE_KEY','CIVILIZATION_AUTH_AIWORKER_EXCHANGE_KEY'].map(n=>handoffEnv?.[n]);need(handoffKeys.every(k=>typeof k==='string'&&/^[A-Za-z0-9_-]{43}$/.test(k)&&Buffer.from(k,'base64url').toString('base64url')===k));
 const keys=[epochKey,ingressKey,oauthContextKey,passwordHmacKey,...flowKeys.map(k=>k.key),...handoffKeys.map(k=>Buffer.from(k,'base64url'))];need(keys.every(k=>Buffer.isBuffer(k)&&k.length===32)&&keys.every((k,i)=>keys.slice(0,i).every(p=>!timingSafeEqual(k,p))));
 const support=createOwnerSupportPgPort(db.support,Client),admissionPort=createAdmissionPgPort(db.admission,Client),lifecycle=createEpochLifecyclePgPort(db.lifecycle,Client),passwordPort=createAtomicPasswordPgPort(db.password,Client),signupPort=createAtomicSignupPgPort(db.signup,Client),oauthPort=createAtomicOAuthPgPort(db.oauth,Client),recoveryPort=createUnissuedRecoveryPgPort(db.recovery,Client),deliveryAckPort=createDeliveryAckPgPort(db.deliveryAck,Client),flowStore=createEncryptedFlowStore({port:createOAuthFlowPgPort(db.flow,Client),activeKeyId:activeFlowKeyId,keys:flowKeys,clock});
 const mutation=createOwnerCutoverHttpV3({origin,providerConfig,epochKey,ingressKey,oauthContextKey,passwordHmacKey,flowStore,lifecycle,passwordPort,signupPort,oauthPort,recoveryPort,deliveryAckPort,repository:support.repository,issueIdentity:issueCivilizationIdentity,readLegalContent:createLegalContentReader({CIVILIZATION_AUTH_LEGAL_DIR:legalDirectory}),admissionPort,handoff:support.handoff,handoffEnv,authorizeRecovery,ttlSeconds,clock,fetcher});
 // Consumer has no approver credential. Only a separately authenticated private caller may invoke issue.
 const epochOwner=createEpochCookieOwner({origin,key:epochKey,clock,port:createEpochConsumePgPort(db.epochConsumer,Client)});
 const codec=createBrowserEpoch({origin,key:epochKey,clock});
 // Private owner only: the approver never holds the epoch signing key.
 function inspectPredecessor(request){need(request.method==='POST'&&new URL(request.url).origin===origin&&request.headers.get('origin')===origin&&request.headers.get('sec-fetch-site')==='same-origin'&&cookieValue(request,'__Host-civilization_auth_session_v1')===null);return cookieValue(request,EPOCH_COOKIE)===null?null:codec.requireRequest(request)}
 return Object.freeze({publicHttp:Object.freeze({dispatch:mutation.dispatch}),privateOwner:Object.freeze({issueEpoch:epochOwner.issue,inspectPredecessor,recover:mutation.recover})});
}
