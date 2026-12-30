// Canonical Civilization auth HTTP client. Browser only: no session token access,
// legacy session fabrication, automatic mutation retry or navigation authority.
const prefix='/api/civilization/auth/';
const revisionHeader='x-civilization-session-revision-v1';
const revisionPattern=/^[0-9a-f]{64}$/;
const codePattern=/^[a-z][a-z0-9_-]{0,63}$/;
const text=(v,max)=>typeof v==='string'&&v.length>0&&[...v].length<=max&&!v.includes('\0');
const exact=(v,keys)=>v!==null&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k));
const state=(status,extra={})=>Object.freeze({status,...extra});
const rejectedCodes={login:{400:['AUTH_LOGIN_INVALID','AUTH_SESSION_REVISION_INVALID'],401:['AUTH_LOGIN_DENIED'],409:['AUTH_SESSION_REPLACED'],428:['AUTH_SESSION_REVISION_REQUIRED'],429:['AUTH_ATTEMPT_LIMITED']},logout:{400:['AUTH_SESSION_REVISION_INVALID'],409:['AUTH_SESSION_REPLACED'],428:['AUTH_SESSION_REVISION_REQUIRED']},signup:{400:['AUTH_REGISTRATION_INVALID'],409:['AUTH_LEGAL_VERSION_CHANGED','AUTH_REGISTRATION_REJECTED'],429:['AUTH_ATTEMPT_LIMITED']}};
const common={400:['AUTH_BODY_INVALID','AUTH_SESSION_COOKIE_INVALID','AUTH_ROUTE_INVALID'],403:['AUTH_ORIGIN_REJECTED','AUTH_INGRESS_REJECTED'],405:['AUTH_METHOD_NOT_ALLOWED'],413:['AUTH_BODY_TOO_LARGE'],415:['AUTH_CONTENT_TYPE_REJECTED','AUTH_CONTENT_ENCODING_REJECTED']};
async function json(res,limit){
 if(res.redirected||!/^application\/json(?:\s*;|$)/i.test(res.headers.get('content-type')||'')||!res.body)throw Error('RESPONSE');
 const reader=res.body.getReader(),decoder=new TextDecoder('utf-8',{fatal:true});let n=0,s='';
 try{for(;;){const {done,value}=await reader.read();if(done)break;n+=value.byteLength;if(n>limit){void reader.cancel().catch(()=>{});throw Error('LIMIT');}s+=decoder.decode(value,{stream:true});}s+=decoder.decode();return JSON.parse(s);}finally{reader.releaseLock();}
}
export function createAuthBrowserClient(fetcher=globalThis.fetch?.bind(globalThis)){
 if(typeof fetcher!=='function')throw Error('AUTH_CLIENT_CONFIGURATION');
 let busy=false,session=null,docs=null;
 async function run(f){if(busy)return state('busy');busy=true;try{return await f();}finally{busy=false;}}
 const call=(path,method,headers={},body)=>fetcher(prefix+path,{method,credentials:'same-origin',cache:'no-store',redirect:'error',headers:{Accept:'application/json',...headers},...(body===undefined?{}:{body:JSON.stringify(body)})});
 async function mutate(path,body,revision){
  const headers={...(revision===undefined?{}:{[revisionHeader]:revision}),...(body===undefined?{}:{'Content-Type':'application/json'})};
  try{const r=await call(path,'POST',headers,body),v=await json(r,65536);
   if(r.status===(path==='signup'?201:200)&&exact(v,['ok'])&&v.ok===true)return state('accepted');
   if(exact(v,['ok','errorCode'])&&v.ok===false&&[...(common[r.status]||[]),...(rejectedCodes[path]?.[r.status]||[])].includes(v.errorCode))return state('rejected',{code:v.errorCode});
  }catch{/* outcome unknown; never resend */}
  return state('unknown');
 }
 return Object.freeze({
  async readSession(){return run(async()=>{session=null;try{const r=await call('session-identity','GET'),v=await json(r,65536);
   if(r.status===401&&exact(v,['ok','errorCode'])&&v.ok===false&&v.errorCode==='AUTH_SESSION_REQUIRED'){session={view:state('anonymous'),revision:'anonymous'};return session.view;}
   const i=v?.identity,rev=r.headers.get(revisionHeader);
   if(r.status!==200||!exact(v,['ok','identity'])||v.ok!==true||!exact(i,['civilizationId','displayName','loginMethod','expiresAt'])||!text(i.civilizationId,256)||!text(i.displayName,128)||!text(i.loginMethod,64)||!text(i.expiresAt,64)||!Number.isFinite(Date.parse(i.expiresAt))||!revisionPattern.test(rev||''))return state('unavailable');
   session={view:state('authenticated',{identity:Object.freeze({...i})}),revision:rev};return session.view;
  }catch{return state('unavailable');}});},
  async login(view,input){return run(async()=>{if(!session||view!==session.view||!exact(input,['loginIdentifier','password'])||!text(input.loginIdentifier,128)||!text(input.password,1024)||new TextEncoder().encode(input.password).length>1024)return state('invalid');const revision=session.revision;session=null;return mutate('login',{loginIdentifier:input.loginIdentifier,password:input.password},revision);});},
  handoffRevision(view){return !busy&&session?.view===view&&view?.status==='authenticated'?session.revision:null;},
  async logout(view){return run(async()=>{if(!session||view!==session.view||session.view.status!=='authenticated')return state('invalid');const revision=session.revision;session=null;return mutate('logout',undefined,revision);});},
  async readDocuments(){return run(async()=>{docs=null;try{const r=await call('registration-documents','GET'),v=await json(r,4*1024*1024);if(r.status!==200||!exact(v,['ok','documents'])||v.ok!==true||!Array.isArray(v.documents)||v.documents.length<2||v.documents.length>64)return state('unavailable');const codes=new Set(),list=[];let bytes=0;for(const d of v.documents){if(!exact(d,['code','version','contentSha256','content'])||!codePattern.test(d.code)||codes.has(d.code)||!text(d.version,128)||!revisionPattern.test(d.contentSha256)||!text(d.content,128*1024)||!d.content.trim())return state('unavailable');const size=new TextEncoder().encode(d.content).length;bytes+=size;if(size>128*1024||bytes>512*1024)return state('unavailable');codes.add(d.code);list.push(Object.freeze({...d}));}if(!codes.has('terms')||!codes.has('privacy'))return state('unavailable');docs=state('documents',{documents:Object.freeze(list)});return docs;}catch{return state('unavailable');}});},
  async signup(view,input,acceptedCodes){return run(async()=>{if(!docs||view!==docs||!exact(input,['loginIdentifier','displayName','password','passwordConfirmation'])||!text(input.loginIdentifier,128)||!text(input.displayName,128)||!text(input.password,1024)||[...input.password].length<15||new TextEncoder().encode(input.password).length>1024||input.password!==input.passwordConfirmation||!Array.isArray(acceptedCodes)||acceptedCodes.length!==docs.documents.length||new Set(acceptedCodes).size!==acceptedCodes.length||!docs.documents.every(d=>acceptedCodes.includes(d.code)))return state('invalid');const legalVersions=Object.fromEntries(docs.documents.map(d=>[d.code,d.version]));docs=null;return mutate('signup',{loginIdentifier:input.loginIdentifier,displayName:input.displayName,password:input.password,passwordConfirmation:input.passwordConfirmation,legalVersions});});}
 });
}
