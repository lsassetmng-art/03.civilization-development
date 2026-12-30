// Shared browser-safe HTTP contract. No identity, token, role or permission input.
export const paths=Object.freeze({preview:'/api/civilization/r37/stage/preview',submit:'/api/civilization/r37/stage/submit'});
export const uuid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
export const digest=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
export const stages=Object.freeze({consume_intent:'消費意思記録',attest_intent:'消費意思証明',write_source_receipt:'送信元受領記録',attest_source_receipt:'送信元受領証明',write_completion:'完了記録',attest_completion:'完了証明'});
const states=['recorded_ack','recorded_observed','rolled_back','unknown','conflict','held'];
const flags=x=>x.execution_authorized===false&&x.retry_allowed===false&&x.release===false;
const exact=(x,keys)=>x!==null&&typeof x==='object'&&!Array.isArray(x)&&Object.keys(x).length===keys.length&&keys.every(k=>Object.hasOwn(x,k));
export function readPreview(x,id){
 if(!exact(x,['operation_id','intent_id','event_id','world','stage','mode','expires_at','preview_sha256','execution_authorized','retry_allowed','release'])||!flags(x)||!uuid(id)||x.operation_id!==id||!uuid(x.intent_id)||!uuid(x.event_id)||!['business','game','governance','streaming','system'].includes(x.world)||!Object.hasOwn(stages,x.stage)||!['normal','recovery'].includes(x.mode)||!Number.isSafeInteger(x.expires_at)||x.expires_at<=0||!digest(x.preview_sha256))return null;
 return Object.freeze({...x});
}
export function readResult(x){
 if(!exact(x,['state','title','detail','status','recorded_at','commit_acknowledged','execution_authorized','retry_allowed','release'])||!flags(x)||!states.includes(x.state)||typeof x.title!=='string'||x.title.length>80||typeof x.detail!=='string'||x.detail.length>200||!(x.status===null||typeof x.status==='string'&&/^[A-Z_]{1,64}$/.test(x.status)))return null;
 const committed=x.state==='recorded_ack'||x.state==='recorded_observed';
 if((committed?(!Number.isSafeInteger(x.recorded_at)||x.recorded_at<=0):x.recorded_at!==null)||x.commit_acknowledged!==(x.state==='recorded_ack'))return null;
 return Object.freeze({...x});
}
