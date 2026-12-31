// Server-only composition. No route mount, no old issuance fallback, no ambient configuration.
import {randomUUID,timingSafeEqual} from 'node:crypto';
import {createBrowserEpoch,cookieValue,EPOCH_COOKIE,OPERATION_HEADER} from './browser-epoch.mjs';
import {createPasswordAuthService} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-password-service.mjs';
import {createAuthHttpHandlers,AUTH_SESSION_COOKIE} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-http-boundary.mjs';
import {createOAuthProviderAuth} from '../growth-applied-delivery-package-e-oauth-provider-v1/provider-auth.mjs';
import {createOAuthHttpBoundary} from '../growth-applied-delivery-package-e-oauth-http-v1/oauth-http.mjs';
import {createIngressVerifier} from '../growth-applied-delivery-package-e-auth-coordination-v1/ingress-admission.mjs';
const need=x=>{if(!x)throw Error('AUTH_OWNER_MUTATION_HOLD')};
const root='/api/civilization/auth/';
const routes=Object.freeze({[root+'login']:['POST','login','password'],[root+'signup']:['POST','signup','signup'],[root+'oauth/start']:['POST','oauth_start','start'],[root+'oauth/callback/google']:['GET','oauth_callback','callback'],[root+'oauth/callback/yahoo']:['GET','oauth_callback','callback']});
const failure=()=>new Response(JSON.stringify({ok:false,errorCode:'AUTH_OWNER_MUTATION_HOLD'}),{status:503,headers:{'Content-Type':'application/json; charset=utf-8','Cache-Control':'private, no-store, max-age=0','Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff','Content-Security-Policy':"default-src 'none'; frame-ancestors 'none'"}});
const methods=(port,names)=>need(port&&names.every(n=>typeof port[n]==='function'));
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
export function createOwnerMutationHttp({origin,epochKey,ingressKey,oauthContextKey,passwordHmacKey,providerConfig,flowStore,lifecycle,passwordPort,signupPort,oauthPort,recoveryPort,repository,issueIdentity,readLegalContent,admissionPort,authorizeBootstrap,authorizeRecovery,ttlSeconds=3600,clock=()=>Math.floor(Date.now()/1000),fetcher=globalThis.fetch}){
 const keys=[epochKey,ingressKey,oauthContextKey,passwordHmacKey];need(keys.every(k=>Buffer.isBuffer(k)&&k.length===32)&&keys.every((k,i)=>keys.slice(0,i).every(p=>!timingSafeEqual(k,p)))&&providerConfig?.origin===origin&&typeof issueIdentity==='function'&&typeof readLegalContent==='function'&&typeof authorizeBootstrap==='function'&&typeof authorizeRecovery==='function'&&Number.isInteger(ttlSeconds)&&ttlSeconds>=60&&ttlSeconds<=86400);
 methods(lifecycle,['open','begin','dispatchOAuth']);methods(passwordPort,['issue']);methods(signupPort,['register']);methods(oauthPort,['issue']);methods(recoveryPort,['recover']);methods(repository,['reserve','documents','credential','resolve','revoke','denied']);methods(admissionPort,['admit']);methods(flowStore,['put','take']);
 const epoch=createBrowserEpoch({origin,key:epochKey,clock}),verify=createIngressVerifier({origin,key:ingressKey,clock});const hmacKey=Buffer.from(passwordHmacKey),contextKey=Buffer.from(oauthContextKey);
 // Only retain the six existing non-issuance repository methods; legacy issue/register are never called.
 const read=Object.freeze(Object.fromEntries(['reserve','documents','credential','resolve','revoke','denied'].map(n=>[n,repository[n].bind(repository)])));
 const anon=req=>need(cookieValue(req,AUTH_SESSION_COOKIE)===null);
 async function passwordHttp(req,e,kind,source){
  const attempt=epoch.attempt(e,kind,req.headers.get(OPERATION_HEADER));let started=false;
  async function begin(expected){need(kind===expected&&!started);started=true;need(await lifecycle.begin(e,attempt,kind)===true)}
  const bound=Object.freeze({...read,
   async issue(account,credential,tokenHash,ttl,correlation,previousTokenHash){need(previousTokenHash===null);await begin('password');return {session_id:await passwordPort.issue({epoch:e,attempt,account,credential,tokenHash,ttl,correlation})}},
   async register(input){await begin('signup');return {account_id:await signupPort.register({epoch:e,attempt,civilizationId:input.civilizationId,identifier:input.loginIdentifier,displayName:input.displayName,passwordHash:input.passwordHash,legalVersions:input.legalVersions,issuanceRef:input.issuanceRef,governingBasis:input.governingBasis,sourceVersion:input.sourceStateVersion,correlation:input.correlationId})}}
  });
  const canonical=await createPasswordAuthService({repository:bound,hmacKey,issueIdentity,ttlSeconds});
  const service=Object.freeze({...canonical,async register(input,source){const docs=await readLegalContent(await canonical.documents());const versions=input?.legalVersions;if(!versions||typeof versions!=='object'||Array.isArray(versions)||Object.keys(versions).length!==docs.length||docs.some(doc=>!Object.hasOwn(versions,doc.code)||versions[doc.code]!==doc.version))return {status:'legal_version_changed'};return canonical.register(input,source)}});
  const handlers=createAuthHttpHandlers({service,publicOrigin:origin,getTrustedSource:async()=>source});return handlers[kind==='password'?'login':'signup'](req);
 }
 async function oauthHttp(req,e,operation){
  let attempt=null,dispatched=false,issued=false,providerName=null;
  const issuer=Object.freeze({async rotate(v){need(operation==='callback'&&dispatched&&!issued&&attempt&&v.previous_token_hash===null&&v.provider===providerName);issued=true;return oauthPort.issue({epoch:e,attempt,provider:v.provider,subjectHash:v.subject_hash,proof:v.proof_sha256,verifiedAt:v.verified_at,tokenHash:v.token_hash,ttl:v.ttl_seconds,correlation:v.correlation_id})}});
  const provider=createOAuthProviderAuth({config:providerConfig,flowStore,issuer,fetcher,clock});
  const scoped=Object.freeze({async start(v){need(operation==='start'&&v.previous_token===null);const r=await provider.start({...v,browser_binding:epoch.oauthBinding(e,v.browser_binding)});const state=new URL(r.authorization_url).searchParams.get('state');attempt=epoch.attempt(e,'oauth',state);need(await lifecycle.begin(e,attempt,'oauth')===true);return r},async finish(v){need(operation==='callback'&&v.previous_token===null&&!dispatched);attempt=epoch.attempt(e,'oauth',v.state);providerName=v.provider;need(await lifecycle.dispatchOAuth(e,attempt)===true);dispatched=true;return provider.finish({...v,browser_binding:epoch.oauthBinding(e,v.browser_binding)})}});
  // The outer gate has consumed a verified ingress proof exactly once. Only this request/operation may reuse that decision.
  let used=false;const boundary=createOAuthHttpBoundary({origin,contextKey,providerAuth:scoped,clock,admit:async(r,o)=>{if(used||r!==req||o!==operation)return false;used=true;return true}});
  return boundary[operation](req);
 }
 return Object.freeze({
  // Private owner service, NOT a public endpoint. Caller must prove first-use bootstrap eligibility.
  async bootstrap(request,ownerEvidence){need(request.method==='POST'&&new URL(request.url).origin===origin&&request.headers.get('origin')===origin&&cookieValue(request,EPOCH_COOKIE)===null);anon(request);need(await authorizeBootstrap(request,ownerEvidence)===true);const b=epoch.mint();need(await lifecycle.open(b.epoch)===true);return b.cookie},
  async dispatch(request){try{const u=new URL(request.url),r=routes[u.pathname];need(u.origin===origin&&!u.hash&&Array.isArray(r)&&request.method===r[0]);const proof=verify(request);need(proof.route===r[1]&&await admissionPort.admit(proof)===true);anon(request);const e=epoch.requireRequest(request);return ['password','signup'].includes(r[2])?await passwordHttp(request,e,r[2],proof.source):await oauthHttp(request,e,r[2]);}catch{return failure()}},
  // Private trusted owner recovery. Raw epoch/attempt and evidence must originate from an independently authorized owner workflow.
  async recover({epoch:e,attempt,ownerEvidence}){need(hex(e)&&hex(attempt));need(await authorizeRecovery(Object.freeze({epoch:e,attempt}),ownerEvidence)===true);const result=await recoveryPort.recover({epoch:e,attempt,correlation:randomUUID()});need(['fenced_no_issue','session_inactive','registered'].includes(result));return result}
 });
}
