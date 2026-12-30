// Trusted server composition. No route mounting, env fallback, or mock credentials.
import {timingSafeEqual} from 'node:crypto';
import {createOAuthProviderAuth} from '../growth-applied-delivery-package-e-oauth-provider-v1/provider-auth.mjs';
import {createOAuthPgIssuer} from '../growth-applied-delivery-package-e-oauth-provider-v1/oauth-pg-issuer.mjs';
import {createOAuthFlowPgPort} from './flow-pg.mjs';
import {createEncryptedFlowStore} from './flow-store.mjs';
import {createOAuthHttpBoundary} from './oauth-http.mjs';
const need=x=>{if(!x)throw Error('OAUTH_RUNTIME_CONFIG_DENIED')};
export function createOAuthRuntime({providerConfig,flowDb,issuerDb,contextKey,activeKeyId,flowKeys,Client,admit,clock=()=>Math.floor(Date.now()/1000)}){
 need(typeof admit==='function'&&typeof Client==='function'&&flowDb&&issuerDb&&flowDb.user!==issuerDb.user&&flowDb.password!==issuerDb.password&&Buffer.isBuffer(contextKey)&&contextKey.length===32&&Array.isArray(flowKeys)&&flowKeys.every(x=>Buffer.isBuffer(x?.key)&&x.key.length===32&&!timingSafeEqual(contextKey,x.key)));
 const port=createOAuthFlowPgPort(flowDb,Client),issuer=createOAuthPgIssuer(issuerDb,Client),flowStore=createEncryptedFlowStore({port,activeKeyId,keys:flowKeys,clock});
 const providerAuth=createOAuthProviderAuth({config:providerConfig,flowStore,issuer,clock});
 return createOAuthHttpBoundary({origin:providerConfig.origin,contextKey,providerAuth,admit,clock});
}
