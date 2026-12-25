// Trusted process composition only. Provisioning, HTTP routes and physical signer/relay isolation are separate release gates.
import {types,isDeepStrictEqual} from 'node:util';
import {createDedicatedTransport} from './transport.mjs';
import {createLiveAuthority} from './live-authority.mjs';
import {createDurablePermitIssuer} from '../growth-applied-delivery-package-c-permit-issuance-v1/permit-issuance.mjs';
import {createIssuedStageWriter} from '../growth-applied-delivery-package-c-permit-issuance-v1/issued-writer.mjs';
import {createRecoveryReader} from '../growth-applied-delivery-package-c-recovery-reader-v1/recovery-reader.mjs';
import {prepareReservation,classifyReservation} from '../growth-applied-delivery-package-c-global-reservation-v1/reservation.mjs';
const need=x=>{if(!x)throw Error('R37C_C_RUNTIME_DENIED')};
const exact=(x,ks)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})))};
const hold=(status)=>Object.freeze({status,recorded_at:null,commit_acknowledged:false,execution_authorized:false,retry_allowed:false,release:false});
export function createDedicatedStageRuntime({commandConfig,manifestSha256,authConfig,configs,recoveryConfigs,destinations,signers,Client,clock=()=>Math.floor(Date.now()/1000)}={}){
 const cs=exact(configs,['issuer','dispatch','peer','relay']),rs=exact(recoveryConfigs,['persona','civilization']),ds=exact(destinations,['persona','civilization']),ss=exact(signers,['persona','civilization']);need(typeof clock==='function');
 const all=[...Object.values(cs),...Object.values(rs)];need(new Set(all.map(x=>x.user)).size===6&&new Set(all.map(x=>x.password)).size===6);const location=x=>[x.host,x.port,x.database].join('|');need(location(rs.persona)===location(cs.issuer)&&location(rs.civilization)===location(cs.peer));
 for(const side of ['persona','civilization']){need(ds[side].deployment===commandConfig.deployment&&ds[side].destination===side&&typeof ss[side]==='function')};need(ds.persona.permit_public_key_base64!==ds.civilization.permit_public_key_base64&&ds.persona.control_public_key_base64!==ds.civilization.control_public_key_base64);need(new Set(Object.values(ds).flatMap(x=>[x.control_public_key_base64,x.permit_public_key_base64])).size===4);
 const transport=createDedicatedTransport({configs:cs,Client}),readers=Object.fromEntries(Object.entries(rs).map(([k,config])=>[k,createRecoveryReader(k,{config,Client})]));
 return Object.freeze({async execute(request,priorOperationId=null){try{
  const auth=createLiveAuthority({commandConfig,manifestSha256,authConfig,request,clock}),side=auth.owner;
  const reserved=await transport.runIssue(side,async ports=>{const cmd=await auth.build(ports,clock()),prep=prepareReservation(cmd,side),q=prep.request;need(classifyReservation(q,await ports.reservation.read(q)).status==='RESERVATION_NOT_OBSERVED_HOLD');const r=await ports.reservation.reserve(cmd);need(r.state==='pending'&&isDeepStrictEqual(r.selector,q.selector)&&r.command_sha256===q.command_sha256&&r.manifest_sha256===q.manifest_sha256&&r.expires_at===q.expires_at);need(classifyReservation(q,await ports.reservation.read(q)).status==='RESERVATION_UNKNOWN_HOLD');await auth.precheck({request:q},ports,clock());return cmd});
  if(reserved.status!=='COMMITTED')return hold(reserved.status==='UNKNOWN'?'RESERVATION_UNKNOWN_HOLD':'RESERVATION_ROLLED_BACK_HOLD');
  const cmd=reserved.value,issuer=createDurablePermitIssuer({config:ds[side],runTransaction:transport.runIssue,authorize:auth.precheck,signPermitBytes:ss[side],clock}),issued=await issuer.issue(cmd,priorOperationId);if(issued.status!=='ISSUANCE_OBSERVED_HOLD')return hold(issued.status);
  return await createIssuedStageWriter({config:ds[side],runAdmissionTransaction:transport.runAdmission,runDestinationTransaction:transport.runWrite,precheck:auth.precheck,recheck:auth.recheck,recoveryReaders:readers,clock}).execute(cmd,issued.envelope);
 }catch{return hold('DENIED_OR_NOT_STARTED_HOLD')}}});
}
