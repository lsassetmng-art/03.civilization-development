// Permanent successor of browser-operation.mjs. Only server receipts authorize clearing a dispatched login marker.
import {createAuthBrowserClient} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-browser-client.mjs';
export const OPERATION_STORAGE_KEY='civilization.auth.operation.v1';
export const OPERATION_LOCK='civilization.auth.mutation.v1';
const OPERATION_HEADER='x-civilization-auth-operation-v1',REVISION='x-civilization-session-revision-v1',prefix='/api/civilization/auth/';
const state=status=>Object.freeze({status});
const revision=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const idPattern=/^[A-Za-z0-9_-]{42}[AEIMQUYcgkosw048]$/;
const noEffect=Object.freeze({login:new Set(['AUTH_LOGIN_INVALID','AUTH_LOGIN_DENIED','AUTH_ATTEMPT_LIMITED']),signup:new Set(['AUTH_REGISTRATION_INVALID','AUTH_ATTEMPT_LIMITED'])});
function opaqueId(crypto){const a=crypto.getRandomValues(new Uint8Array(32));return btoa(String.fromCharCode(...a)).replace(/\+/g,'-').replace(/\//g,'_').replace(/=+$/,'')}
function marker(raw){try{const v=JSON.parse(raw);if(!v||Object.getPrototypeOf(v)!==Object.prototype||typeof v.operation!=='string'||!idPattern.test(v.operation)||!['login','signup'].includes(v.kind))return null;const ks=Object.keys(v).sort().join(',');if(v.version===1&&ks==='kind,operation,version')return v;if(v.version===2&&v.kind==='login'&&ks==='expectedRevision,kind,operation,version'&&revision(v.expectedRevision))return v;return null}catch{return null}}
export function createOwnerBrowserClientV2({fetcher=globalThis.fetch?.bind(globalThis),locks=globalThis.navigator?.locks,storage,crypto=globalThis.crypto}={}){
 if(typeof fetcher!=='function')throw Error('AUTH_CLIENT_CONFIGURATION');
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
  const response=await fetcher(path,{...init,headers});
  if(ctx.kind==='login'&&response.status===200)ctx.expected=response.headers.get(REVISION);
  return response;
 });
 async function withLock(task){if(localBusy)return state('busy');if(typeof locks?.request!=='function')return state('unavailable');localBusy=true;try{return await locks.request(OPERATION_LOCK,{mode:'exclusive',ifAvailable:true},async lock=>lock?task():state('busy'))}catch{return state('unavailable')}finally{localBusy=false}}
 function clear(store,raw){if(store.getItem(OPERATION_STORAGE_KEY)!==raw)return false;store.removeItem(OPERATION_STORAGE_KEY);return store.getItem(OPERATION_STORAGE_KEY)===null}
 async function issue(kind,args){return withLock(async()=>{
  const store=getStorage();if(!store||typeof store.getItem!=='function'||typeof store.setItem!=='function'||typeof store.removeItem!=='function'||typeof crypto?.getRandomValues!=='function')return state('unavailable');
  const prior=store.getItem(OPERATION_STORAGE_KEY);if(prior!==null)return state(marker(prior)?'reconciliation_required':'unavailable');
  const id=opaqueId(crypto);if(!idPattern.test(id))return state('unavailable');
  const ctx={kind,id,store,dispatched:false,marker:null,expected:null};pending=ctx;
  try{
   const r=await client[kind](...args);
   if(!ctx.dispatched)return store.getItem(OPERATION_STORAGE_KEY)===null?r:state('reconciliation_required');
   if(r.status==='accepted'&&kind==='login'){
    if(!revision(ctx.expected)||store.getItem(OPERATION_STORAGE_KEY)!==ctx.marker)return state('reconciliation_required');
    const raw=JSON.stringify({version:2,kind,operation:id,expectedRevision:ctx.expected});
    store.setItem(OPERATION_STORAGE_KEY,raw);if(store.getItem(OPERATION_STORAGE_KEY)!==raw)return state('reconciliation_required');
    const view=await client.readSession(); // owner confirms actual cookie receipt transaction before returning identity.
    if(view.status!=='authenticated'||client.handoffRevision(view)!==ctx.expected)return state('reconciliation_required');
    return clear(store,raw)?r:state('reconciliation_required');
   }
   if(r.status==='accepted'||(r.status==='rejected'&&noEffect[kind].has(r.code)))return clear(store,ctx.marker)?r:state('reconciliation_required');
   return r.status==='unknown'?r:state('reconciliation_required');
  }catch{return state(ctx.dispatched?'unknown':'unavailable')}finally{pending=null}
 })}
 // A reload may resolve only an acknowledged login with the exact persisted revision. Never erase a v1 unknown marker.
 async function readSession(){return withLock(async()=>{const view=await client.readSession();if(view.status==='authenticated'){const store=getStorage(),raw=store.getItem(OPERATION_STORAGE_KEY),v=marker(raw);if(v?.version===2&&client.handoffRevision(view)===v.expectedRevision&&!clear(store,raw))return state('unavailable')}return view})}
 return Object.freeze({readSession,readDocuments:client.readDocuments,handoffRevision:client.handoffRevision,login:(...a)=>issue('login',a),signup:(...a)=>issue('signup',a),logout:(...a)=>withLock(()=>client.logout(...a))});
}
