// Trusted E composition, separate from the D privileged coordinator and claim DB worker.
// authenticate/loadPrepared must be backed by independently verified server-side sources.
// This module does not install any HTTP route or define a new privilege-bearing IPC listener.
import {types} from 'node:util';
import {packet} from '../growth-applied-delivery-package-e-stage-http-v2/stage-http.mjs';
import {createClaimedStageHttpBoundary} from '../growth-applied-delivery-package-e-stage-http-v2/claimed-stage-http.mjs';
const need=x=>{if(!x)throw Error('R37E_PRIVATE_BOUNDARY_DENIED')};
function exact(x,ks){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})));}
export function createPrivateStageBoundary(input){
 const a=exact(input,['origin','deployment','authenticate','loadPrepared','claim','stageExecutor','clock']);
 const d=exact(a.stageExecutor,['preflight','execute']);need([a.authenticate,a.loadPrepared,a.claim,d.preflight,d.execute,a.clock].every(f=>typeof f==='function'));
 return createClaimedStageHttpBoundary({origin:a.origin,deployment:a.deployment,clock:a.clock,authenticate:a.authenticate,claim:a.claim,
  async loadPrepared(actor,id){const data=await a.loadPrepared(actor,id);if(data===null)return null;const p=packet(data,actor,id,a.deployment,a.clock());
   // The existing D authority verifier must accept the canonical proof before it is displayed or spent.
   if(await d.preflight(p.request)!==true)return null;
   // Check time again after HTTPS verification and private DB reads; never extend the expiry.
   const canonical=Object.freeze({request:p.request,prior_operation_id:p.prior});packet(canonical,actor,id,a.deployment,a.clock());return canonical;
  },execute:(request,prior)=>d.execute(request,prior)});
}
