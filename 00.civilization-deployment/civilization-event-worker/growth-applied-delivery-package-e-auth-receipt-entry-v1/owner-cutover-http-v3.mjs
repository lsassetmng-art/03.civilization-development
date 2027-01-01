// Permanent successor of owner-mutation-http.mjs after epoch-authority SQL cutover.
// Bootstrap is removed, not stubbed. Cookie issuance is owned by the epoch consumer.
import {randomUUID,timingSafeEqual} from 'node:crypto';
import {createBrowserEpoch,cookieValue,OPERATION_HEADER} from '../growth-applied-delivery-package-e-auth-owner-http-v1/browser-epoch.mjs';
import {sessionRevision} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-session-revision.mjs';
import {hashSessionToken} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-credential-crypto.mjs';
import {createPasswordAuthService} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-password-service.mjs';
import {createAuthHttpHandlers,AUTH_SESSION_COOKIE} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-http-boundary.mjs';
import {createHandoffHttpHandlers} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-handoff-http.mjs';
import {createOAuthProviderAuth} from '../growth-applied-delivery-package-e-oauth-provider-v1/provider-auth.mjs';
import {createOAuthHttpBoundary} from '../growth-applied-delivery-package-e-oauth-http-v1/oauth-http.mjs';
import {createIngressVerifier} from '../growth-applied-delivery-package-e-auth-coordination-v1/ingress-admission.mjs';
const need=x=>{if(!x)throw Error('AUTH_OWNER_MUTATION_HOLD')};
const root='/api/civilization/auth/';
const routes=Object.freeze({[root+'login']:['POST','login','password'],[root+'signup']:['POST','signup','signup'],[root+'session-identity']:['GET','session','session'],[root+'registration-documents']:['GET','documents','documents'],[root+'logout']:['POST','logout','logout'],[root+'continue']:['GET','continue','continue'],[root+'oauth/start']:['POST','oauth_start','start'],[root+'oauth/callback/google']:['GET','oauth_callback','callback'],[root+'oauth/callback/yahoo']:['GET','oauth_callback','callback']});
const machineRoutes=Object.freeze({[root+'handoff/persona-exchange']:'persona',[root+'handoff/exchange']:'aiworker',[root+'handoff/persona-session']:'persona-session',[root+'handoff/aiworker-session']:'aiworker-session'});
const failure=()=>new Response(JSON.stringify({ok:false,errorCode:'AUTH_OWNER_MUTATION_HOLD'}),{status:503,headers:{'Content-Type':'application/json; charset=utf-8','Cache-Control':'private, no-store, max-age=0','Referrer-Policy':'no-referrer','X-Content-Type-Options':'nosniff','Content-Security-Policy':"default-src 'none'; frame-ancestors 'none'"}});
const methods=(port,names)=>need(port&&names.every(n=>typeof port[n]==='function'));
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
export function createOwnerCutoverHttpV3({origin,epochKey,ingressKey,oauthContextKey,passwordHmacKey,providerConfig,flowStore,lifecycle,passwordPort,signupPort,oauthPort,recoveryPort,deliveryAckPort,repository,issueIdentity,readLegalContent,admissionPort,handoff,handoffEnv,authorizeRecovery,ttlSeconds=3600,clock=()=>Math.floor(Date.now()/1000),fetcher=globalThis.fetch}){
 const keys=[epochKey,ingressKey,oauthContextKey,passwordHmacKey];need(keys.every(k=>Buffer.isBuffer(k)&&k.length===32)&&keys.every((k,i)=>keys.slice(0,i).every(p=>!timingSafeEqual(k,p)))&&providerConfig?.origin===origin&&typeof issueIdentity==='function'&&typeof readLegalContent==='function'&&typeof authorizeRecovery==='function'&&Number.isInteger(ttlSeconds)&&ttlSeconds>=60&&ttlSeconds<=86400);
 methods(lifecycle,['begin','dispatchOAuth','cancelPending']);methods(passwordPort,['issue']);methods(signupPort,['register']);methods(oauthPort,['issue']);methods(recoveryPort,['recover']);methods(deliveryAckPort,['ack']);methods(repository,['reserve','documents','credential','resolve','revoke','denied']);methods(admissionPort,['admit']);methods(flowStore,['put','take']);methods(handoff,['issue','exchange','resolve']);
 need(handoffEnv&&handoffEnv.CIVILIZATION_AUTH_HANDOFF_ENABLED==='yes');
 const handoffKeys=['CIVILIZATION_AUTH_PERSONA_EXCHANGE_KEY','CIVILIZATION_AUTH_AIWORKER_EXCHANGE_KEY'].map(n=>handoffEnv[n]);need(handoffKeys.every(k=>typeof k==='string'&&/^[A-Za-z0-9_-]{43}$/.test(k)&&Buffer.from(k,'base64url').toString('base64url')===k));const decoded=handoffKeys.map(k=>Buffer.from(k,'base64url'));need(decoded.every((k,i)=>keys.every(p=>!timingSafeEqual(p,k))&&decoded.slice(0,i).every(p=>!timingSafeEqual(p,k))));
 const handoffSettings=Object.freeze({...Object.fromEntries(['CIVILIZATION_AUTH_HANDOFF_ENABLED','CIVILIZATION_AUTH_PERSONA_EXCHANGE_KEY','CIVILIZATION_AUTH_AIWORKER_EXCHANGE_KEY','CIVILIZATION_PORTAL_PUBLIC_BASE_URL','AIWORKEROS_PUBLIC_BASE_URL'].map(k=>[k,handoffEnv[k]])),CIVILIZATION_AUTH_INGRESS_KEY:ingressKey.toString('base64url'),CIVILIZATION_AUTH_HMAC_KEY:passwordHmacKey.toString('base64url')});
 for(const k of ['CIVILIZATION_PORTAL_PUBLIC_BASE_URL','AIWORKEROS_PUBLIC_BASE_URL']){const u=new URL(handoffSettings[k]);need(u.protocol==='https:'&&u.origin===handoffSettings[k]&&u.origin!==origin)}need(handoffSettings.CIVILIZATION_PORTAL_PUBLIC_BASE_URL!==handoffSettings.AIWORKEROS_PUBLIC_BASE_URL);
 const epoch=createBrowserEpoch({origin,key:epochKey,clock}),verify=createIngressVerifier({origin,key:ingressKey,clock});const hmacKey=Buffer.from(passwordHmacKey),contextKey=Buffer.from(oauthContextKey);
 // Only retain the six existing non-issuance repository methods; legacy issue/register are never called.
 const read=Object.freeze(Object.fromEntries(['reserve','documents','credential','resolve','revoke','denied'].map(n=>[n,repository[n].bind(repository)])));
 const anon=req=>need(cookieValue(req,AUTH_SESSION_COOKIE)===null);
 async function requestService(req,e,kind){
  const attempt=['password','signup'].includes(kind)?epoch.attempt(e,kind,req.headers.get(OPERATION_HEADER)):null;let started=false;
  async function begin(expected){need(attempt!==null&&kind===expected&&!started);started=true;need(await lifecycle.begin(e,attempt,kind)===true)}
  const bound=Object.freeze({...read,
   async issue(account,credential,tokenHash,ttl,correlation,previousTokenHash){need(previousTokenHash===null);await begin('password');return {session_id:await passwordPort.issue({epoch:e,attempt,account,credential,tokenHash,ttl,correlation})}},
   async register(input){await begin('signup');return {account_id:await signupPort.register({epoch:e,attempt,civilizationId:input.civilizationId,identifier:input.loginIdentifier,displayName:input.displayName,passwordHash:input.passwordHash,legalVersions:input.legalVersions,issuanceRef:input.issuanceRef,governingBasis:input.governingBasis,sourceVersion:input.sourceStateVersion,correlation:input.correlationId})}}
  });
  const canonical=await createPasswordAuthService({repository:bound,hmacKey,issueIdentity,ttlSeconds});
  return Object.freeze({...canonical,async documents(){return readLegalContent(await canonical.documents())},async register(input,source){const docs=await readLegalContent(await canonical.documents());const versions=input?.legalVersions;if(!versions||typeof versions!=='object'||Array.isArray(versions)||Object.keys(versions).length!==docs.length||docs.some(doc=>!Object.hasOwn(versions,doc.code)||versions[doc.code]!==doc.version))return {status:'legal_version_changed'};return canonical.register(input,source)}});
 }
 // Read operations share a service without any request-specific issuance capability.
 let readService;
 function getReadService(){return readService??=(requestService(null,null,'read').catch(error=>{readService=undefined;throw error}))}
 // A session-identity read or a valid continuation presents the actual received cookie.
 // Do not acknowledge an issuance merely because the Set-Cookie response was written.
 async function receivedSession(token){
  const base=await getReadService(),identity=await base.resolve(token);if(!identity)return null;
  need(await deliveryAckPort.ack({tokenHash:hashSessionToken(token),correlation:randomUUID()})===true);
  const current=await base.resolve(token);need(current&&current.sessionId===identity.sessionId);return current;
 }
 async function canonicalHttp(req,e,kind,source){
  const base=await (['password','signup'].includes(kind)?requestService(req,e,kind):getReadService());
  let issuedRevision=null;const service=kind==='session'?Object.freeze({...base,resolve:receivedSession}):kind==='password'?Object.freeze({...base,async login(...args){const v=await base.login(...args);if(v.status==='authenticated')issuedRevision=sessionRevision({sessionId:v.sessionId});return v}}):base;
  const handlers=createAuthHttpHandlers({service,publicOrigin:origin,getTrustedSource:async()=>source});const response=await handlers[kind==='password'?'login':kind](req);
  if(kind==='password'&&response.status===200){need(hex(issuedRevision));const headers=new Headers(response.headers);headers.set('x-civilization-session-revision-v1',issuedRevision);return new Response(response.body,{status:response.status,headers})}
  return response;
 }
 async function handoffHttp(req,operation,admitted){
  const dispatch=createHandoffHttpHandlers({env:handoffSettings,verifyIngress:r=>need(admitted&&r===req&&operation==='continue'),getSession:receivedSession,getService:async()=>handoff});
  return dispatch(operation,req);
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
  async dispatch(request){try{const u=new URL(request.url);need(u.origin===origin&&!u.hash);if(Object.hasOwn(machineRoutes,u.pathname)){need(request.method==='POST'&&!u.search);return await handoffHttp(request,machineRoutes[u.pathname],false)}const r=routes[u.pathname];need(Array.isArray(r)&&request.method===r[0]);const proof=verify(request);need(proof.route===r[1]&&await admissionPort.admit(proof)===true);if(r[2]==='continue')return await handoffHttp(request,'continue',true);if(['session','documents','logout'].includes(r[2]))return await canonicalHttp(request,null,r[2],proof.source);anon(request);const e=epoch.requireRequest(request);return ['password','signup'].includes(r[2])?await canonicalHttp(request,e,r[2],proof.source):await oauthHttp(request,e,r[2]);}catch{return failure()}},
  // Private trusted owner recovery. Raw epoch/attempt and evidence must originate from an independently authorized owner workflow.
  async recover({epoch:e,attempt,ownerEvidence}){need(hex(e)&&hex(attempt));need(await authorizeRecovery(Object.freeze({epoch:e,attempt}),ownerEvidence)===true);const result=await recoveryPort.recover({epoch:e,attempt,correlation:randomUUID()});need(['fenced_no_issue','registered'].includes(result));return result}
 });
}
