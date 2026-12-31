// Private one-tick composition only. Scheduling and secret delivery are external.
import {types} from 'node:util';
import {createCoordMaintenanceV2PgPort} from './coord-maintenance-v2-pg.mjs';
import {createFlowMaintenancePgPort} from '../growth-applied-delivery-package-e-auth-coordination-v1/coordination-pg.mjs';
import {runAuthMaintenanceV2} from './maintenance-job-v2.mjs';
const need=x=>{if(!x)throw Error('AUTH_MAINTENANCE_RUNTIME_HOLD')};
const plain=(x,keys)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===keys.length);return Object.fromEntries(keys.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]}))};
export function createAuthMaintenanceRuntime(input){
 const {db,Client,retireLimit,limit}=plain(input,['db','Client','retireLimit','limit']);
 const cfg=plain(db,['coord','flow']);const keys=['host','port','database','user','password','ca'];
 const a=plain(cfg.coord,keys),b=plain(cfg.flow,keys);
 need(Number.isInteger(retireLimit)&&retireLimit>=1&&retireLimit<=100&&Number.isInteger(limit)&&limit>=1&&limit<=1000);
 need(a.host===b.host&&a.port===b.port&&a.database===b.database&&a.user!==b.user&&a.password!==b.password);
 need([a.ca,b.ca].every(c=>typeof c==='string'||Buffer.isBuffer(c))&&Buffer.from(a.ca).equals(Buffer.from(b.ca)));
 const coord=createCoordMaintenanceV2PgPort(a,Client),flow=createFlowMaintenancePgPort(b,Client);let running=false;
 return Object.freeze({async runOnce(){need(!running);running=true;try{return await runAuthMaintenanceV2({coord,flow,retireLimit,limit})}finally{running=false}}});
}
