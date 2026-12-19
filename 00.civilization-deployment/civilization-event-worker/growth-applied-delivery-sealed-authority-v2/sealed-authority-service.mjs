// R37B: transaction orchestration, not a DB/Auth adapter or an authorization grant.
import {types} from 'node:util';
import {verify} from 'node:crypto';
import {approvalBytes,approvalKeys,reviewKeys,fingerprint} from '../growth-applied-delivery-sealed-contract-v1/applied-approval.mjs';
import {createSealedRecordVerifier} from '../growth-applied-delivery-sealed-contract-v1/sealed-record.mjs';
const deny=()=>new Error('R37_AUTHORITY_DENIED');
const need=x=>{if(!x)throw deny();};
const hex=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const uuid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const flags=Object.freeze({terminal:false,clearance:false,dispatch_resume:false,day_close:false});
const reviewFields=['review_id','canonical_bytes_hex','signature_hex','source_envelope_hex','receiver_envelope_hex','seal_validation_hex','signed_sha256','review_receipt_sha256'];
function exact(x,keys){need(x!==null&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===keys.length);return Object.fromEntries(keys.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d&&d.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]}));}
function decode(record,keys){const a=JSON.parse(Buffer.from(record.canonical_bytes_hex,'hex').toString('utf8'));need(Array.isArray(a)&&a.length===keys.length);return Object.freeze(Object.fromEntries(keys.map((k,i)=>[k,a[i]])));}
function equal(a,b){return Object.keys(a).length===Object.keys(b).length&&Object.keys(a).every(k=>a[k]===b[k]);}
function sealedReviewInput(r){const body=decode(r,reviewKeys);return {pair:{source:JSON.parse(Buffer.from(r.source_envelope_hex,'hex')),receiver:JSON.parse(Buffer.from(r.receiver_envelope_hex,'hex'))},selector:Object.fromEntries(['round_id','world','event_id','wire_sha256'].map(k=>[k,body[k]])),review:{body,signature:Buffer.from(r.signature_hex,'hex').toString('base64url')}};}
function approvalSnapshot(envelope,key,deployment){const e=exact(envelope,['body','signature']),raw=approvalBytes(e.body),values=JSON.parse(raw.toString('utf8')),body=Object.freeze(Object.fromEntries(approvalKeys.map((k,i)=>[k,values[i]]))),s=e.signature;need(typeof s==='string'&&/^[A-Za-z0-9_-]{86}$/.test(s));const sig=Buffer.from(s,'base64url');need(sig.length===64&&sig.toString('base64url')===s&&verify(null,raw,key,sig));need(body.version==='persona-applied-delivery-resolution-approval-v1'&&body.deployment===deployment&&body.operation==='approve_applied_delivery_reconciliation'&&body.action==='record_applied_delivery_reconciliation'&&body.signing_key_sha256===fingerprint(key)&&hex(body.seal_validation_sha256)&&uuid(body.review_id)&&uuid(body.approval_id)&&uuid(body.decision_id)&&uuid(body.authorizing_event_id));return Object.freeze({body,signature:s});}
function request(input,approval){const x=exact(input,approval?['approval','accessToken','handoffRef']:['pair','selector','review','accessToken','handoffRef']);need(typeof x.accessToken==='string'&&x.accessToken.length>0&&Buffer.byteLength(x.accessToken)<=16384&&hex(x.handoffRef));return x;}
function makeService(kind,{config,authVerifier,personaDb,civilizationDb}={}){
 const v=createSealedRecordVerifier(config),approvalKey=config.approvalPublicKey,deployment=config.deployment;
 need(typeof authVerifier?.verifyAccessToken==='function'&&typeof personaDb?.begin==='function'&&typeof civilizationDb?.begin==='function');
 const approval=kind==='approval';
 return Object.freeze({async run(input){let p,c,committing=false,committed=false,rollbackUnconfirmed=false;
  try{
   const x=request(input,approval);let record,stored,body,env;
   if(approval){env=approvalSnapshot(x.approval,approvalKey,deployment);body=env.body;}
   else{record=v.verifyReview({pair:x.pair,selector:x.selector,review:x.review});body=decode(record,reviewKeys);}
   const proof=async()=>{const q=await authVerifier.verifyAccessToken(x.accessToken);need(q&&q.aal==='aal2'&&q.sub===body.actor_persona_user_id&&q.session_id===body.actor_persona_session_id);const json=JSON.stringify(q);need(typeof json==='string'&&Buffer.byteLength(json)<=4096);const parsed=JSON.parse(json);need(parsed.aal==='aal2'&&parsed.sub===body.actor_persona_user_id&&parsed.session_id===body.actor_persona_session_id);return json;};
   const checkFresh=()=>{const now=Math.floor(Date.now()/1000);need(Number.isSafeInteger(body.issued_at)&&Number.isSafeInteger(body.expires_at)&&body.issued_at<=now&&now<body.expires_at&&body.expires_at-body.issued_at<=120);if(record){const r=approval?v.verifyApproval({storedReview:stored,approval:env},now):v.verifyReview(sealedReviewInput(record),now);need(equal(record,r));}};
   checkFresh();const first=await proof();checkFresh();
   p=await personaDb.begin();
   if(approval){stored=Object.freeze(exact(await p.loadReview(body.review_id),reviewFields));record=v.verifyApproval({storedReview:stored,approval:env});need(record.review_id===body.review_id);}
   checkFresh();const reviewerBody=approval?decode(stored,reviewKeys):null;
   const reviewerAppointment=reviewerBody?.authorizing_event_id??null;
   const expectedAuth=Object.freeze({actor_appointment_id:body.authorizing_event_id,reviewer_appointment_id:reviewerAppointment});
   const expected=approval?record.signed_sha256:record.review_receipt_sha256;
   const authorization=async(method,claims)=>{const e=method==='recheck'?{...expectedAuth,record_digest:expected}:expectedAuth;const result=exact(await p[method](record,claims),Object.keys(e));need(equal(e,result));};
   await authorization('check',first);
   c=await civilizationDb.begin();const bodyJson=JSON.stringify(body);
   const reviewerJson=approval?JSON.stringify(reviewerBody):null;
   const checkSubjects=async()=>{need(await c.subject(x.handoffRef,bodyJson)===body.actor_binding_id);if(approval){need(typeof c.reviewerSubject==='function');need(await c.reviewerSubject(reviewerJson)===reviewerBody.actor_binding_id);}};
   await checkSubjects();
   checkFresh();
   need(await p.record(record,first)===expected);
   const final=await proof();checkFresh();
   if(approval){const reread=exact(await p.loadReview(body.review_id),reviewFields);need(equal(stored,reread));}
   await authorization('recheck',final);
   await checkSubjects();checkFresh();
   committing=true;await p.commit();committed=true;
   return Object.freeze(approval?{approval_id:record.approval_id,decision_id:record.decision_id,approval_signed_sha256:expected,...flags}:{review_id:record.review_id,review_receipt_sha256:expected,...flags});
  }catch{
   if(p&&!committing){try{await p.rollback();}catch{rollbackUnconfirmed=true;}}
   throw Error(committing&&!committed?'R37_AUTHORITY_COMMIT_OUTCOME_UNKNOWN':rollbackUnconfirmed?'R37_AUTHORITY_ROLLBACK_UNCONFIRMED':'R37_AUTHORITY_DENIED');
  }finally{
   if(c)try{await c.rollback();}catch{}
   for(const t of [c,p])if(t)try{await t.close();}catch{}
  }
 }});
}
// Each factory must be wired to distinct operation-specific ports, not a shared runtime role.
export const createSealedReviewService=deps=>makeService('review',deps);
export const createSealedApprovalService=deps=>makeService('approval',deps);
