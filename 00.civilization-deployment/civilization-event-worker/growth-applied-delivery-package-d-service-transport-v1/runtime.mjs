// Deployment composition: no database password or private signing key is an input.
import {types,isDeepStrictEqual} from 'node:util';
import {lstatSync} from 'node:fs';
import {protectedParent,safeEnvironment} from '../growth-applied-delivery-package-d-signer-process-v1/local-path.mjs';
import {createIsolatedSigningPort} from '../growth-applied-delivery-package-d-signer-process-v1/issuer-adapter.mjs';
import {createLiveAuthority} from '../growth-applied-delivery-package-c-dedicated-transport-v1/live-authority.mjs';
import {createDurablePermitIssuer} from '../growth-applied-delivery-package-c-permit-issuance-v1/permit-issuance.mjs';
import {createIssuedStageWriter} from '../growth-applied-delivery-package-c-permit-issuance-v1/issued-writer.mjs';
import {prepareReservation,classifyReservation} from '../growth-applied-delivery-package-c-global-reservation-v1/reservation.mjs';
import {createFenceVerifier} from '../growth-applied-delivery-package-c-destination-fence-v1/fence.mjs';
import {composeRoleTransport} from './coordinator.mjs';
import {createRoleClient,roleNames} from './role-ipc.mjs';
const need=x=>{if(!x)throw Error('R37D_SERVICE_RUNTIME_DENIED')};
const exact=(o,ks)=>{need(o&&typeof o==='object'&&!types.isProxy(o)&&Object.getPrototypeOf(o)===Object.prototype&&Reflect.ownKeys(o).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(o,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})))};
const hold=status=>Object.freeze({status,recorded_at:null,commit_acknowledged:false,execution_authorized:false,retry_allowed:false,release:false});
export function createServiceStageRuntime(input){
 const a=exact(input,['commandConfig','manifestSha256','authConfig','destinations','roleEndpoints','signerEndpoints','clock']);need(typeof a.clock==='function'&&process.getuid()>0&&process.getgid()>0&&safeEnvironment());
 const ds=exact(a.destinations,['persona','civilization']),es=exact(a.roleEndpoints,roleNames),ss=exact(a.signerEndpoints,['persona','civilization']);
 const roles=Object.fromEntries(roleNames.map(k=>[k,exact(es[k],['path','uid','gid'])]));const signs=Object.fromEntries(['persona','civilization'].map(k=>[k,exact(ss[k],['path','uid','gid','timeoutMs'])]));
 const all=[...Object.values(roles),...Object.values(signs)];for(const k of ['uid','gid','path'])need(new Set(all.map(e=>e[k])).size===8);need(all.every(e=>e.uid!==process.getuid()&&e.gid!==process.getgid()));const groups=new Set([process.getgid(),...all.map(e=>e.gid)]);need(process.getgroups().every(g=>groups.has(g))&&all.every(e=>process.getgroups().includes(e.gid)));
 for(const e of all){protectedParent(e.path,e.uid,e.gid,0o750);const st=lstatSync(e.path);need(st.isSocket()&&st.uid===e.uid&&st.gid===e.gid&&(st.mode&0o7777)===0o660)}
 const signers=Object.fromEntries(['persona','civilization'].map(side=>{const d=exact(ds[side],['deployment','destination','permit_public_key_base64','control_public_key_base64']);need(d.deployment===a.commandConfig.deployment&&d.destination===side);createFenceVerifier(d);return [side,createIsolatedSigningPort({trustedConfig:{deployment:d.deployment,destination:side,permit_public_key_base64:d.permit_public_key_base64},endpoint:signs[side]})]}));need(new Set(Object.values(ds).flatMap(x=>[x.control_public_key_base64,x.permit_public_key_base64])).size===4);
 const opens=Object.fromEntries(roleNames.map(k=>[k,createRoleClient(k,roles[k])]));const transport=composeRoleTransport(k=>opens[k]());const readers=Object.fromEntries(['persona','civilization'].map(k=>[k,Object.freeze({async read(s){const t=await opens[k+'_reader']();try{return await t.read(s)}finally{await t.close()}}})]));
 const clock=a.clock,commandConfig=a.commandConfig,manifestSha256=a.manifestSha256,authConfig=a.authConfig;
 return Object.freeze({async execute(request,priorOperationId=null){try{
  const auth=createLiveAuthority({commandConfig,manifestSha256,authConfig,request,clock}),side=auth.owner;
  const reserved=await transport.runIssue(side,async ports=>{const cmd=await auth.build(ports,clock()),prep=prepareReservation(cmd,side),q=prep.request;need(classifyReservation(q,await ports.reservation.read(q)).status==='RESERVATION_NOT_OBSERVED_HOLD');const r=await ports.reservation.reserve(cmd);need(r.state==='pending'&&isDeepStrictEqual(r.selector,q.selector)&&r.command_sha256===q.command_sha256&&r.manifest_sha256===q.manifest_sha256&&r.expires_at===q.expires_at);need(classifyReservation(q,await ports.reservation.read(q)).status==='RESERVATION_UNKNOWN_HOLD');await auth.precheck({request:q},ports,clock());return cmd});
  if(reserved.status!=='COMMITTED')return hold(reserved.status==='UNKNOWN'?'RESERVATION_UNKNOWN_HOLD':'RESERVATION_ROLLED_BACK_HOLD');
  const cmd=reserved.value,issuer=createDurablePermitIssuer({config:ds[side],runTransaction:transport.runIssue,authorize:auth.precheck,signPermitBytes:signers[side],clock}),issued=await issuer.issue(cmd,priorOperationId);if(issued.status!=='ISSUANCE_OBSERVED_HOLD')return hold(issued.status);
  return await createIssuedStageWriter({config:ds[side],runAdmissionTransaction:transport.runAdmission,runDestinationTransaction:transport.runWrite,precheck:auth.precheck,recheck:auth.recheck,recoveryReaders:readers,clock}).execute(cmd,issued.envelope);
 }catch{return hold('DENIED_OR_NOT_STARTED_HOLD')}}});
}
