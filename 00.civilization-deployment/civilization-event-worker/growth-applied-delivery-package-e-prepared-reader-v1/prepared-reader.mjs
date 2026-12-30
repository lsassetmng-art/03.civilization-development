// E-side read-only composition. No writer, signing key, listener or credential acquisition.
import {types} from 'node:util';
import {unpack} from '../growth-applied-delivery-package-e-prepared-store-v1/prepared-store.mjs';
import {createPreparedPgReader} from '../growth-applied-delivery-package-e-prepared-store-v1/prepared-pg.mjs';
import {actor,packet} from '../growth-applied-delivery-package-e-stage-http-v2/stage-http.mjs';
import {uuid} from '../growth-applied-delivery-package-e-stage-http-v2/wire.mjs';
const need=x=>{if(!x)throw Error('R37E_PREPARED_READER_HOLD')};
function exact(x,ks){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})));}
const epoch=t=>Number.isSafeInteger(t)&&t>0;
export function createPreparedStageReader(input){
 const a=exact(input,['deployment','reader','clock']);const {deployment,clock}=a,r=exact(a.reader,['readPrepared']);
 need(typeof deployment==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(deployment)&&typeof clock==='function'&&typeof r.readPrepared==='function');
 return Object.freeze({async loadPrepared(liveActor,id,liveCredentials){
  const start=clock();need(epoch(start)&&uuid(id));const v=actor(liveActor,start),{expires_at:ignored,...scope}=v;
  const raw=await r.readPrepared(Object.freeze({id,deployment,scope:Object.freeze(scope)}));
  const now=clock();need(epoch(now)&&now>=start);actor(v,now);if(raw===null)return null;
  const record=exact(unpack(raw),['request','prior_operation_id']);const q=exact(record.request,['operation','grant','observation_pair','observed_at','attestation']);
  // Existing packet contract checks shape, identity and scope. D verifies signatures and authority.
  const p=packet({request:{...q,credentials:liveCredentials},prior_operation_id:record.prior_operation_id},v,id,deployment,now);
  const b=p.request.operation.body;need(b.expires_at<=v.expires_at&&b.expires_at-b.issued_at<=120&&b.issued_at>0);
  if(p.request.grant!==null){const g=p.request.grant.body;need(g.issued_at>0&&g.expires_at-g.issued_at<=120&&g.expires_at>now);}
  return Object.freeze({request:p.request,prior_operation_id:p.prior});
 }});
}
export function createPreparedPgStageReader(input,Client){const a=exact(input,['deployment','config','clock']);return createPreparedStageReader({deployment:a.deployment,reader:createPreparedPgReader(a.config,Client),clock:a.clock});}
