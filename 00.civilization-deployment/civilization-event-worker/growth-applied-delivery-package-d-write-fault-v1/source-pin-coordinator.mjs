// Generated from pinned transport; transaction/commit/cleanup order unchanged.
import {isDeepStrictEqual} from 'node:util';
const need=x=>{if(!x)throw Error('R37D_REMOTE_TRANSPORT_DENIED')};
const outcome=(status,value=null)=>Object.freeze({status,value});
export function composeRoleTransport(openRole){need(typeof openRole==='function');
 const run=mode=>async(destination,work)=>{need(['persona','civilization'].includes(destination)&&typeof work==='function');const write=mode==='write',target=write?destination:'persona';let p,b,value,commitSent=false,confirmed=false,knownRollback=false,cleanup=true;
 try{p=await openRole(mode==='issue'?'issuer':'dispatch');need(await p.lock()===true);const ck=write&&destination==='civilization'?'relay':'peer';b=await openRole(ck);need(await b.lock()===true);const dest=destination==='persona'?p:b;
 const destinationPort=Object.freeze({readFence:dest.readFence,readAttempt:dest.readAttempt,...(write?{async write(x){need(x?.request&&x.proof);const id=x.request.selector.operation_id;const r=await p.reservation.read(x.request),i=await p.ledger.read(id),d=await p.ledger.readDispatch(id);need(r.state==='committed'&&isDeepStrictEqual(r.selector,x.request.selector)&&r.manifest_sha256===x.request.manifest_sha256&&r.command_sha256===x.request.command_sha256&&r.expires_at===x.request.expires_at&&r.reserved_at===x.proof.body.reserved_at&&i.state==='issued'&&isDeepStrictEqual(i.body,x.proof.body)&&isDeepStrictEqual(i.proof,x.proof)&&d.state==='claimed'&&d.signed_sha256===x.proof.signed_sha256);return dest.write(x,d.signed_sha256)}}:{})});
 value=await work(Object.freeze({ledger:p.ledger,reservation:p.reservation,destination:destinationPort,authority:Object.freeze({persona:p.authority,civilization:b.authority})}));
 need(await p.check()===true&&await b.check()===true);commitSent=true;const result=await (target==='persona'?p:b).finish('COMMIT');confirmed=result==='COMMIT';knownRollback=result==='ROLLBACK';
 }catch{}finally{for(const [side,t] of [['civilization',b],['persona',p]])if(t&&!(commitSent&&side===target))try{await t.rollback()}catch{cleanup=false}for(const t of [b,p])if(t)try{await t.close()}catch{cleanup=false}}
 if(confirmed&&(cleanup||write))return outcome('COMMITTED',value);if(knownRollback&&cleanup)return outcome('ROLLED_BACK');if(commitSent||!cleanup)return outcome('UNKNOWN');return outcome('ROLLED_BACK');};
 return Object.freeze({runIssue:run('issue'),runAdmission:run('admit'),runWrite:run('write')});
}
