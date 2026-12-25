// Trusted owner integration component. No external API, runtime capability, or key provisioning.
// The signing callback is a protected composition dependency. This component does not provide
// durable single-issuance or live Auth; do not deploy as a permit authority.
import {createHash,randomUUID} from 'node:crypto';
import {isDeepStrictEqual,types} from 'node:util';
import {prepareReservation,classifyReservation} from '../growth-applied-delivery-package-c-global-reservation-v1/reservation.mjs';
import {createFenceVerifier,fenceBytes} from '../growth-applied-delivery-package-c-destination-fence-v1/fence.mjs';
const need=x=>{if(!x)throw Error('R37C_C_PERMIT_ASSEMBLY_DENIED')};
const pos=x=>Number.isSafeInteger(x)&&x>0;
const exact=(x,ks)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})))};
export function createOwnerPermitAssembler({config,signPermitBytes,clock=()=>Math.floor(Date.now()/1000)}={}){
 const c=exact(config,['deployment','destination','control_public_key_base64','permit_public_key_base64']);
 const verifier=createFenceVerifier(c),fp=createHash('sha256').update(Buffer.from(c.permit_public_key_base64,'base64')).digest('hex');
 need(typeof signPermitBytes==='function'&&typeof clock==='function');
 return Object.freeze({async assemble(command,reservationPort,destinationPort,priorOperationId=null){
  const prepared=prepareReservation(command,c.destination),q=prepared.request;need(q.selector.deployment===c.deployment);
  const read=async()=>{const at=clock();need(pos(at)&&at<q.expires_at);const r=classifyReservation(q,await reservationPort.read(q));need(r.status==='RESERVATION_OBSERVED_HOLD'&&r.reserved_at<=at);const f=verifier.observeFence(await destinationPort.readFence(c.deployment),at);need(f.state==='committed'&&f.proof.body.enabled===true&&f.proof.body.manifest_sha256===q.manifest_sha256);
   const a=verifier.observeAttempt(await destinationPort.readAttempt(q.selector.operation_id),q.selector.operation_id,at);need(a.state==='absent');let prev=null;if(priorOperationId!==null){need(q.selector.grant_id!==null&&q.selector.stage!=='consume_intent');prev=verifier.observeAttempt(await destinationPort.readAttempt(priorOperationId),priorOperationId,at);need(prev.state==='nonexecution'&&['deployment','intent_id','world','event_id','wire_sha256','stage'].every(k=>prev.permit.body[k]===q.selector[k]));}
   return {r,f,prev};};
  const v=await read(),at=clock();need(pos(at)&&at<q.expires_at&&at>=v.r.reserved_at);
  const body=Object.freeze({version:'r37c-c-destination-permit-v1',destination:c.destination,signing_key_sha256:fp,...q.selector,manifest_sha256:q.manifest_sha256,command_sha256:q.command_sha256,reservation_expires_at:q.expires_at,reserved_at:v.r.reserved_at,fence_revision:v.f.proof.body.revision,fence_sha256:v.f.proof.signed_sha256,permit_id:randomUUID(),prior_operation_id:priorOperationId,prior_nonexecution_sha256:v.prev?.closure.signed_sha256??null,issued_at:at,expires_at:Math.min(at+120,q.expires_at)});
  const signature=await signPermitBytes(fenceBytes('permit',body));const envelope=Object.freeze({body,signature});
  // Re-read under the caller's still-held owner transaction locks. Any changed proof is denied.
  need(isDeepStrictEqual(await read(),v));const checked=verifier.write(command,envelope,{...q,state:'committed',reserved_at:v.r.reserved_at},clock());
  return Object.freeze({envelope,checked,observation:Object.freeze({...q,state:'committed',reserved_at:v.r.reserved_at})});
 }});
}
