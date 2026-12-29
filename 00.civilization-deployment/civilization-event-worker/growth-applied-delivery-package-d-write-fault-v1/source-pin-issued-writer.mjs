// Trusted composition boundary: no HTTP route, no raw SQL grant, no real Auth or credentials.
import {isDeepStrictEqual,types} from 'node:util';
import {prepareReservation,classifyReservation} from '../growth-applied-delivery-package-c-global-reservation-v1/reservation.mjs';
import {createFenceVerifier} from '../growth-applied-delivery-package-c-destination-fence-v1/fence.mjs';
import {createRecoveryReconciler} from '../growth-applied-delivery-package-c-recovery-reader-v1/recovery-reader.mjs';
const need=x=>{if(!x)throw Error('R37C_C_ISSUED_WRITER_DENIED')};
const pos=x=>Number.isSafeInteger(x)&&x>0;
function exact(x,ks){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})))}
const result=(status,recorded_at=null,commit_acknowledged=false)=>Object.freeze({status,recorded_at,commit_acknowledged,execution_authorized:false,retry_allowed:false,release:false});
// Admission transaction commits the one permanent send claim in Persona before any destination write.
// No API to resume an existing claim; absence of receipt after ambiguity never enables a second send.
// Trusted transaction port keeps Persona authority locks + local destination write lock until local COMMIT.
// precheck rebuilds the exact branded command from trusted current reads. recheck performs live authority checks
// on the same signed command without treating its own uncommitted row as a committed prior observation.
export function createIssuedStageWriter({config,runAdmissionTransaction,runDestinationTransaction,precheck,recheck,recoveryReaders,clock=()=>Math.floor(Date.now()/1000)}={}){
 const c=exact(config,['deployment','destination','control_public_key_base64','permit_public_key_base64']),ver=createFenceVerifier(c),reconcile=createRecoveryReconciler(recoveryReaders);
 need([runAdmissionTransaction,runDestinationTransaction,precheck,recheck,clock].every(x=>typeof x==='function'));
 return Object.freeze({async execute(command,envelope){let prep,attempted=false,ack=null;try{
  prep=prepareReservation(command,c.destination);const q=prep.request,id=q.selector.operation_id;need(q.selector.deployment===c.deployment);
  const fresh=async(ports,after)=>{const at=clock();need(pos(at)&&at<q.expires_at);const cmd=await (after?recheck:precheck)(Object.freeze({request:q,operation_id:id}),ports,at);need(prepareReservation(cmd,c.destination).raw===prep.raw);
   const l=exact(await ports.ledger.read(id),['state','body','proof']);need(l.state==='issued'&&l.body&&l.proof&&isDeepStrictEqual(l.body,l.proof.body));
   const r=classifyReservation(q,await ports.reservation.read(q));need(r.status==='RESERVATION_OBSERVED_HOLD');const obs={...q,state:'committed',reserved_at:r.reserved_at};const w=ver.write(command,envelope,obs,at);need(isDeepStrictEqual(w.proof,l.proof));
   const f=ver.observeFence(await ports.destination.readFence(c.deployment),at);need(f.state==='committed'&&f.proof.body.enabled&&f.proof.body.manifest_sha256===q.manifest_sha256&&f.proof.body.revision===w.proof.body.fence_revision&&f.proof.signed_sha256===w.proof.body.fence_sha256);
   const a=ver.observeAttempt(await ports.destination.readAttempt(id),id,at);need(a.state===(after?'unknown':'absent'));let prior=null;if(w.proof.body.prior_operation_id!==null){prior=ver.observeAttempt(await ports.destination.readAttempt(w.proof.body.prior_operation_id),w.proof.body.prior_operation_id,at);need(prior.state==='nonexecution'&&prior.closure.signed_sha256===w.proof.body.prior_nonexecution_sha256&&['deployment','intent_id','world','event_id','wire_sha256','stage'].every(k=>prior.permit.body[k]===q.selector[k]))}return {w,f,l,prior};};
  const dispatch=async ports=>exact(await ports.ledger.readDispatch(id),['state','signed_sha256']);
  const admitted=exact(await runAdmissionTransaction(c.destination,async ports=>{const pre=await fresh(ports,false),d=await dispatch(ports);need(d.state==='absent'&&d.signed_sha256===null);const a=exact(await ports.ledger.claimDispatch(q,pre.w.proof),['state','operation_id']);need(a.state==='pending_dispatch'&&a.operation_id===id);const pending=await dispatch(ports);need(pending.state==='unknown'&&pending.signed_sha256===null);need(isDeepStrictEqual(await fresh(ports,false),pre));return pre.w.proof.signed_sha256}),['status','value']);
  if(admitted.status==='ROLLED_BACK')return result('ADMISSION_ROLLED_BACK_HOLD');
  if(admitted.status!=='COMMITTED')return result('ADMISSION_UNKNOWN_HOLD');
  need(typeof admitted.value==='string'&&/^[0-9a-f]{64}$/.test(admitted.value));
  const tx=await runDestinationTransaction(c.destination,async ports=>{
   const before=await fresh(ports,false),d=await dispatch(ports);need(d.state==='claimed'&&d.signed_sha256===admitted.value&&d.signed_sha256===before.w.proof.signed_sha256);attempted=true;
   const r=exact(await ports.destination.write(before.w),['stage','intent_id','operation_id','recorded_at','commit_confirmed']);need(r.stage===q.selector.stage&&r.intent_id===q.selector.intent_id&&r.operation_id===id&&pos(r.recorded_at)&&r.recorded_at<before.w.proof.body.expires_at&&r.commit_confirmed===false);ack=r;
   const after=await fresh(ports,true);need(isDeepStrictEqual(before,after)&&isDeepStrictEqual(d,await dispatch(ports)));return r;
  });
  const out=exact(tx,['status','value']);if(out.status==='COMMITTED'&&ack&&isDeepStrictEqual(ack,out.value))return result('COMMITTED_ACK_HOLD',ack.recorded_at,true);
  if(out.status==='ROLLED_BACK')return result('ROLLED_BACK_HOLD');
 }catch{}
 if(!attempted||!prep)return result('DENIED_OR_NOT_STARTED_HOLD');
 // No retry. Exact cross-OS recovery is the only response to a possible ambiguous destination commit.
 try{const r=await reconcile.inspect(prep.request.selector);return result(r.status,r.recorded_at,false)}catch{return result('UNKNOWN_HOLD')}
 }});
}
