// Presentation boundary only. Input MUST be the trusted server-side result of
// createServiceStageRuntime.execute; never accept a browser-supplied result as evidence.
// No auth decision, database access, retries, or action enablement in this module.
import { types } from 'node:util';
const fields=Object.freeze(['status','recorded_at','commit_acknowledged','execution_authorized','retry_allowed','release']);
const definitions=Object.freeze({
  COMMITTED_ACK_HOLD: ['recorded_ack','書込確定・応答確認','対象操作の確定応答を確認。次操作の許可ではありません。'],
  COMMITTED_OBSERVED_HOLD: ['recorded_observed','書込確定・独立証拠確認','独立読取で対象操作の確定を確認。次操作の許可ではありません。'],
  RESERVATION_ROLLED_BACK_HOLD: ['rolled_back','予約rollback確認','予約TXのrollbackを確認。再送は許可されません。'],
  ADMISSION_ROLLED_BACK_HOLD: ['rolled_back','送信claim rollback確認','送信claim TXのrollbackを確認。再送は許可されません。'],
  ROLLED_BACK_HOLD: ['rolled_back','書込rollback確認','書込TXのrollbackを確認。先行証拠は別途確認が必要です。'],
  RESERVATION_UNKNOWN_HOLD: ['unknown','予約結果不明','予約確定の有無を断定できません。再送せず証拠を確認してください。'],
  ADMISSION_UNKNOWN_HOLD: ['unknown','送信claim結果不明','送信claimの確定を断定できません。再送せず証拠を確認してください。'],
  ISSUANCE_HOLD: ['unknown','発行保留','発行claim・署名・記録の状態を断定できません。再送は許可されません。'],
  DENIED_OR_NOT_STARTED_HOLD: ['held','拒否または未開始','この結果だけでは先行処理の不存在を証明できません。'],
  UNKNOWN_HOLD: ['unknown','書込結果不明','独立証拠が不足しています。再送は許可されません。'],
  CONFLICT_HOLD: ['conflict','証拠不一致','証拠が矛盾しています。操作せず調査してください。'],
  NOT_OBSERVED_HOLD: ['unknown','書込証拠未観測','両OSで証拠が未観測でもrollbackの証明にはなりません。'],
});
function display(state,title,detail,status=null,recordedAt=null,ack=false){
 return Object.freeze({state,title,detail,status,recorded_at:recordedAt,commit_acknowledged:ack,execution_authorized:false,retry_allowed:false,release:false});
}
function invalid(){return display('unknown','結果確認不能','結果形式が不正または未対応です。操作を再送せず、証拠を確認してください。');}
export function presentExecutionResult(input){
 try {
  if(!input||typeof input!=='object'||types.isProxy(input)||Object.getPrototypeOf(input)!==Object.prototype||Reflect.ownKeys(input).length!==fields.length)return invalid();
  const r=Object.create(null);
  for(const k of fields){const d=Object.getOwnPropertyDescriptor(input,k);if(!d?.enumerable||!Object.hasOwn(d,'value'))return invalid();r[k]=d.value;}
  if(typeof r.status!=='string'||!Object.hasOwn(definitions,r.status)||r.execution_authorized!==false||r.retry_allowed!==false||r.release!==false)return invalid();
  const committed=r.status==='COMMITTED_ACK_HOLD'||r.status==='COMMITTED_OBSERVED_HOLD';
  if(committed?(!Number.isSafeInteger(r.recorded_at)||r.recorded_at<=0):r.recorded_at!==null)return invalid();
  if(r.commit_acknowledged!==(r.status==='COMMITTED_ACK_HOLD'))return invalid();
  return display(...definitions[r.status],r.status,r.recorded_at,r.commit_acknowledged);
 }catch{return invalid();}
}
