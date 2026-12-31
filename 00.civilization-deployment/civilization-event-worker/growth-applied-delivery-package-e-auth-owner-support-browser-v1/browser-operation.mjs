import {createAuthBrowserClient} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-browser-client.mjs';

// The browser is not an identity authority. Locks serialize cooperating same-origin tabs;
// the owner DB remains authoritative, including after storage loss or cookie loss.
export const OPERATION_STORAGE_KEY='civilization.auth.operation.v1';
export const OPERATION_LOCK='civilization.auth.mutation.v1';
const OPERATION_HEADER='x-civilization-auth-operation-v1';
const prefix='/api/civilization/auth/';
const state=status=>Object.freeze({status});
const idPattern=/^[A-Za-z0-9_-]{43}$/;
const noEffect=Object.freeze({login:new Set(['AUTH_LOGIN_INVALID','AUTH_LOGIN_DENIED','AUTH_ATTEMPT_LIMITED']),signup:new Set(['AUTH_REGISTRATION_INVALID','AUTH_ATTEMPT_LIMITED'])});
function opaqueId(crypto){const a=crypto.getRandomValues(new Uint8Array(32));return btoa(String.fromCharCode(...a)).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'')}
function validMarker(raw){try{const v=JSON.parse(raw);return v!==null&&Object.getPrototypeOf(v)===Object.prototype&&Object.keys(v).length===3&&v.version===1&&['login','signup'].includes(v.kind)&&typeof v.operation=== 'string'&&idPattern.test(v.operation)&&/^[AEIMQUYcgkosw048]$/.test(v.operation.at(-1))}catch{return false}}
export function createOwnerBrowserClient({fetcher=globalThis.fetch?.bind(globalThis),locks=globalThis.navigator?.locks,storage,crypto=globalThis.crypto}={}){
 if(typeof fetcher!=='function')throw Error('AUTH_CLIENT_CONFIGURATION');
 // Access to localStorage may throw in restricted browsers; fail closed before dispatch.
 const getStorage=()=>storage??globalThis.localStorage;
 let pending=null,localBusy=false;
 const client=createAuthBrowserClient(async(path,init)=>{
  if(![prefix+'login',prefix+'signup'].includes(path)||init?.method!=='POST')return fetcher(path,init);
  const ctx=pending;if(!ctx||path!==prefix+ctx.kind||ctx.dispatched)throw Error('AUTH_OPERATION_HOLD');
  const headers=new Headers(init.headers);if(headers.has(OPERATION_HEADER))throw Error('AUTH_OPERATION_HEADER');
  const raw=JSON.stringify({version:1,kind:ctx.kind,operation:ctx.id});
  if(ctx.store.getItem(OPERATION_STORAGE_KEY)!==null)throw Error('AUTH_OPERATION_PENDING');
  ctx.store.setItem(OPERATION_STORAGE_KEY,raw);
  if(ctx.store.getItem(OPERATION_STORAGE_KEY)!==raw)throw Error('AUTH_OPERATION_STORAGE');
  ctx.marker=raw;ctx.dispatched=true;headers.set(OPERATION_HEADER,ctx.id);
  return fetcher(path,{...init,headers});
 });
 async function withLock(task){
  if(localBusy)return state('busy');
  if(typeof locks?.request!=='function')return state('unavailable');
  localBusy=true;
  try{return await locks.request(OPERATION_LOCK,{mode:'exclusive',ifAvailable:true},async lock=>lock?task():state('busy'))}
  catch{return state('unavailable')}finally{localBusy=false}
 }
 async function issue(kind,args){return withLock(async()=>{
  const store=getStorage();if(!store||typeof store.getItem!=='function'||typeof store.setItem!=='function'||typeof store.removeItem!=='function'||typeof crypto?.getRandomValues!=='function')return state('unavailable');
  const prior=store.getItem(OPERATION_STORAGE_KEY);
  if(prior!==null)return state(validMarker(prior)?'reconciliation_required':'unavailable');
  const id=opaqueId(crypto);if(!idPattern.test(id))return state('unavailable');
  const ctx={kind,id,store,dispatched:false,marker:null};pending=ctx;
  try{
   const r=await client[kind](...args);
   if(!ctx.dispatched)return store.getItem(OPERATION_STORAGE_KEY)===null?r:state('reconciliation_required');
   // Only acknowledged success or known pre-issuance denial permits marker removal.
   // All other results remain held; never reuse an operation ID or infer DB recovery.
   if(r.status==='accepted'||(r.status==='rejected'&&noEffect[kind].has(r.code))){
    if(store.getItem(OPERATION_STORAGE_KEY)!==ctx.marker)return state('reconciliation_required');
    store.removeItem(OPERATION_STORAGE_KEY);
    return store.getItem(OPERATION_STORAGE_KEY)===null?r:state('reconciliation_required');
   }
   return r.status==='unknown'?r:state('reconciliation_required');
  }catch{return state(ctx.dispatched?'unknown':'unavailable')}finally{pending=null}
 })}
 return Object.freeze({readSession:client.readSession,readDocuments:client.readDocuments,handoffRevision:client.handoffRevision,login:(...a)=>issue('login',a),signup:(...a)=>issue('signup',a),logout:(...a)=>withLock(()=>client.logout(...a))});
}
