// Only the already-authorized private D coordinator principal may instantiate this port.
// Never instantiate in Next/web, a public listener, or a claim-storage process.
import {createPublicKey} from 'node:crypto';
import {types} from 'node:util';
import {createServiceStageRuntime} from '../growth-applied-delivery-package-d-service-transport-v1/runtime.mjs';
import {createLiveAuthority} from '../growth-applied-delivery-package-c-dedicated-transport-v1/live-authority.mjs';
import {createRoleClient,roleNames} from '../growth-applied-delivery-package-d-service-transport-v1/role-ipc.mjs';
import {verifyAuthorityTransactions} from './authority-read.mjs';
import {uuid,digest} from '../growth-applied-delivery-package-e-stage-http-v2/wire.mjs';
const need=x=>{if(!x)throw Error('R37E_PRIVATE_EXECUTOR_DENIED')};
function exact(x,ks){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})));}
const fields=['reviewPublicKey','approvalPublicKey','sourceObservationPublicKey','receiverObservationPublicKey','receiptPublicKey','intentPublicKey','completionPublicKey'];
const sides=['persona','civilization'];
const hold=(status='DENIED_OR_NOT_STARTED_HOLD')=>Object.freeze({status,recorded_at:null,commit_acknowledged:false,execution_authorized:false,retry_allowed:false,release:false});
export function createDStageExecutor(input){
 const a=exact(input,['commandConfig','manifestSha256','authConfig','destinations','roleEndpoints','signerEndpoints']);
 const raw=exact(a.commandConfig,['deployment',...fields]);need(typeof raw.deployment==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(raw.deployment)&&digest(a.manifestSha256));
 const commandConfig=Object.freeze({deployment:raw.deployment,...Object.fromEntries(fields.map(f=>{const pem=raw[f];need(typeof pem==='string'&&pem.length<4096&&pem.startsWith('-----BEGIN PUBLIC KEY-----\n'));const k=createPublicKey(pem);need(k.asymmetricKeyType==='ed25519'&&k.export({type:'spki',format:'pem'})===pem);return [f,k]}))});
 const ac=exact(a.authConfig,['issuer','apiKey','ca','timeoutMs']);need(typeof ac.ca==='string'||Buffer.isBuffer(ac.ca));const authConfig=Object.freeze({...ac,ca:Buffer.from(ac.ca)});
 const map=(v,ks,fields)=>{const e=exact(v,ks);return Object.freeze(Object.fromEntries(ks.map(k=>[k,exact(e[k],fields)])))};
 const destinations=map(a.destinations,sides,['deployment','destination','permit_public_key_base64','control_public_key_base64']);
 const roleEndpoints=map(a.roleEndpoints,roleNames,['path','uid','gid']);
 const signerEndpoints=map(a.signerEndpoints,sides,['path','uid','gid','timeoutMs']);
 const clock=()=>Math.floor(Date.now()/1000),manifestSha256=a.manifestSha256;
 // Real D topology / protected sockets / non-root identity checked at construction.
 const runtime=createServiceStageRuntime({commandConfig,manifestSha256,authConfig,destinations,roleEndpoints,signerEndpoints,clock});
 const opens=Object.freeze({issuer:createRoleClient('issuer',roleEndpoints.issuer),peer:createRoleClient('peer',roleEndpoints.peer)});
 let busy=false;
 return Object.freeze({async preflight(request){if(busy)return false;busy=true;try{const auth=createLiveAuthority({commandConfig,manifestSha256,authConfig,request,clock});return await verifyAuthorityTransactions(k=>opens[k](),auth,clock)}catch{return false}finally{busy=false}},async execute(request,prior){if(busy||!(prior===null||uuid(prior)))return hold();busy=true;try{return await runtime.execute(request,prior)}catch{return hold('SERVICE_UNKNOWN_HOLD')}finally{busy=false}}});
}
