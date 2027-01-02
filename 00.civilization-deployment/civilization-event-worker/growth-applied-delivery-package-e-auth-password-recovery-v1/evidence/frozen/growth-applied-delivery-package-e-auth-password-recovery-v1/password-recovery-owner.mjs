// Private proof producer. The caller must be the trusted gateway composition,
// not a public browser route. It never issues a session or returns an identity.
import {createHash,createHmac,randomBytes,randomUUID} from 'node:crypto';
import {hashPassword,verifyPassword} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-credential-crypto.mjs';
import {OPERATION_HEADER} from '../growth-applied-delivery-package-e-auth-owner-http-v1/browser-epoch.mjs';
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const uuid=x=>typeof x==='string'&&/^[a-f0-9]{8}(?:-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const text=(x,n)=>typeof x==='string'&&x.length>0&&[...x].length<=n&&!x.includes('\0')&&Buffer.from(x,'utf8').toString('utf8')===x;
const op=x=>typeof x==='string'&&/^[A-Za-z0-9_-]{43}$/.test(x)&&Buffer.from(x,'base64url').toString('base64url')===x;
const state=status=>Object.freeze({status});
const random=()=>randomBytes(32).toString('hex');
export async function createPasswordRecoveryOwner({repository,approval,epoch,ingress,hmacKey,clock=Date.now}){
 if(!['reserve','credential','denied'].every(k=>typeof repository?.[k]==='function')||typeof approval?.approve!=='function'||typeof epoch?.requireRequest!=='function'||typeof epoch?.attempt!=='function'||typeof ingress!=='function'||!Buffer.isBuffer(hmacKey)||hmacKey.length!==32||typeof clock!=='function')throw Error('PASSWORD_RECOVERY_CONFIGURATION');
 const key=Buffer.from(hmacKey),dummy=await hashPassword(randomBytes(32).toString('base64url'));
 const digest=(scope,value)=>createHmac('sha256',key).update('civilization-auth-v1\0').update(scope).update('\0').update(value,'utf8').digest('hex');
 return Object.freeze({async authorize(request,input){
  try{
   if(request.method!=='POST'||!input||Object.getPrototypeOf(input)!==Object.prototype||Object.keys(input).sort().join(',')!=='loginIdentifier,password,purpose'||!text(input.loginIdentifier,128)||/^\s*$/.test(input.loginIdentifier)||/^ | $/.test(input.loginIdentifier)||!text(input.password,1024)||Buffer.byteLength(input.password,'utf8')>1024||!['account','signup'].includes(input.purpose))return state('denied');
   // Verified gateway source and purpose-specific admission are mandatory before scrypt.
   const admitted=await ingress(request);if(!admitted||admitted.route!=='password_recovery'||!hex(admitted.source)||admitted.allowed!==true)return state('denied');
   const operation=request.headers.get(OPERATION_HEADER);let e=null,a=null;
   if(operation!==null){if(!op(operation))return state('denied');e=epoch.requireRequest(request);a=epoch.attempt(e,input.purpose==='signup'?'signup':'password',operation);if(!hex(e)||!hex(a))return state('denied');}
   else if(input.purpose==='signup')return state('denied');
   if(await repository.reserve('login',digest('source',admitted.source),digest('identifier',input.loginIdentifier))!==true)return state('denied');
   const started=clock();if(!Number.isSafeInteger(started)||started<=0)return state('denied');
   const credential=await repository.credential(input.loginIdentifier);
   const verified=await verifyPassword(input.password,credential?.password_hash||dummy);
   if(!verified||!uuid(credential?.account_id)||!uuid(credential?.identity_credential_id)){await repository.denied(randomUUID());return state('denied');}
   const evidenceHash=random(),approvalHash=random();
   const result=await approval.approve({verifiedAccount:credential.account_id,credential:credential.identity_credential_id,credentialDigest:createHash('sha256').update(credential.password_hash,'utf8').digest('hex'),evidenceHash,approvalHash,verifiedAt:new Date(started).toISOString(),purpose:input.purpose,epoch:e,attempt:a});
   if(result!==true)return state('denied');
   // Only the private orchestration port receives this one-use approval.
   return Object.freeze({status:'approved',approvalHash});
  }catch{return state('unknown')}
 }});
}
// The consumer has a separate dedicated DB login; it cannot approve or verify.
export function createPasswordRecoveryExecutor({consume}){
 if(typeof consume?.consume!=='function')throw Error('PASSWORD_RECOVERY_CONFIGURATION');
 return Object.freeze({async execute(approval){try{if(!approval||Object.keys(approval).sort().join(',')!=='approvalHash,status'||approval.status!=='approved'||!hex(approval.approvalHash))return state('denied');const r=await consume.consume({approvalHash:approval.approvalHash,correlation:randomUUID()});return state(['recovered','registered','denied'].includes(r)?r:'unknown')}catch{return state('unknown')}}});
}
