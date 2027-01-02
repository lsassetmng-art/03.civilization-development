// Screen orchestration only. The owner DB remains authoritative; no cookie or identity is fabricated.
import {createOwnerBrowserClientV2,OPERATION_LOCK,OPERATION_STORAGE_KEY} from './browser-operation-v2.mjs';
import {createEpochEntryBrowser} from './epoch-entry-browser.mjs';
import {createRecoveryBrowser} from './recovery-browser.mjs';
import {authOwnerNavigation} from './auth-owner-navigation.mjs';
const state=status=>Object.freeze({status});
const blocked=()=>state('reconciliation_required');
function browserOAuth(fields){
 const form=document.createElement('form');form.method='POST';form.action='/api/civilization/auth/oauth/start';form.enctype='application/x-www-form-urlencoded';form.target='_self';
 for(const [name,value] of Object.entries(fields)){const field=document.createElement('input');field.type='hidden';field.name=name;field.value=value;form.append(field)}
 document.body.append(form);try{HTMLFormElement.prototype.submit.call(form)}catch(e){form.remove();throw e}
}
export function createAuthScreenClient({fetcher=globalThis.fetch?.bind(globalThis),locks=globalThis.navigator?.locks,storage,crypto=globalThis.crypto,navigateOAuth=browserOAuth,navigateRecoveryOAuth}={}){
 const store=()=>storage??globalThis.localStorage;
 const owner=createOwnerBrowserClientV2({fetcher,locks,storage,crypto}),entry=createEpochEntryBrowser({fetcher});
 const recovery=createRecoveryBrowser({fetcher,locks,storage,navigateOAuth:navigateRecoveryOAuth});
 let session=null,prepared=false,busy=false,oauthDispatched=false,recoveryAllowed=false;
 function noPending(){try{return store()?.getItem(OPERATION_STORAGE_KEY)===null}catch{return false}}
 async function exclusive(fn){if(busy||oauthDispatched)return state('busy');if(typeof locks?.request!=='function')return state('unavailable');busy=true;try{return await locks.request(OPERATION_LOCK,{mode:'exclusive',ifAvailable:true},async lock=>{if(!lock)return state('busy');if(!noPending())return blocked();return fn()})}catch{return state('unknown')}finally{busy=false}}
 async function readSession(){if(busy||oauthDispatched)return state('busy');busy=true;try{prepared=false;session=null;recoveryAllowed=false;const v=await owner.readSession();if(!noPending()){recoveryAllowed=true;return blocked()}if(v.status==='anonymous'||v.status==='authenticated')session=v;recoveryAllowed=v.status==='anonymous';return v}finally{busy=false}}
 async function prepare(mode){if(session?.status!=='anonymous')return state('unavailable');prepared=false;return exclusive(async()=>{const r=await entry[mode]();if(!noPending())return blocked();prepared=r.status==='ready';return r})}
 async function mutation(method,...args){if(busy||oauthDispatched)return state('busy');if(!noPending())return blocked();if(method==='logout'?session?.status!=='authenticated':session?.status!=='anonymous'||!prepared)return state('unavailable');if(method!=='signup'&&args[0]!==session)return state('invalid');busy=true;try{prepared=false;session=null;recoveryAllowed=false;return await owner[method](...args)}finally{busy=false}}
 async function reconcile(method,...args){if(busy||oauthDispatched)return state('busy');if(!recoveryAllowed)return state('unavailable');busy=true;try{prepared=false;session=null;const r=await recovery[method](...args);if(method==='startOAuth'&&['dispatched','unknown'].includes(r.status))oauthDispatched=true;return r}finally{busy=false}}
 return Object.freeze({recoverUnissued:()=>reconcile('recoverUnissued'),recoverPassword:input=>reconcile('recoverPassword',input),startRecoveryOAuth:(...a)=>reconcile('startOAuth',...a),confirmRecoveryOAuth:()=>reconcile('confirmOAuth'),readSession,readDocuments:()=>busy||oauthDispatched?Promise.resolve(state('busy')):owner.readDocuments(),handoffRevision:v=>!busy&&!oauthDispatched&&noPending()&&v===session?owner.handoffRevision(v):null,
  prepareFirst:()=>prepare('prepareFirst'),rotate:()=>prepare('rotate'),recoverUnused:()=>prepare('recoverUnused'),login:(...a)=>mutation('login',...a),signup:(...a)=>mutation('signup',...a),logout:(...a)=>mutation('logout',...a),
  startOAuth(provider,search,locale){if(!['google','yahoo'].includes(provider)||session?.status!=='anonymous'||!prepared||typeof search!=='string'||search.length>2048||authOwnerNavigation(search,locale).status!=='ready')return Promise.resolve(state('invalid'));return exclusive(async()=>{prepared=false;oauthDispatched=true;try{navigateOAuth(Object.freeze({provider,navigation:search,locale}));return state('dispatched')}catch{return state('unknown')}})}
 });
}
