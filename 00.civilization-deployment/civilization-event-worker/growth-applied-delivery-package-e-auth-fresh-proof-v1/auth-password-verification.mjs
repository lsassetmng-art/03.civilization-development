// Shared private credential verification. No session, account or recovery-write authority.
import {createHash,createHmac,randomBytes,randomUUID} from 'node:crypto';
import {hashPassword,verifyPassword} from './auth-credential-crypto.mjs';
const need=v=>{if(!v)throw Error('AUTH_CREDENTIAL_VERIFICATION_HOLD')};
const uuid=v=>typeof v==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(v)&&v!=='00000000-0000-0000-0000-000000000000';
const validText=(v,max)=>typeof v==='string'&&v.length>0&&[...v].length<=max&&!v.includes('\0')&&Buffer.from(v,'utf8').toString('utf8')===v;
const hash=v=>createHash('sha256').update(v).digest('hex');
export async function createPasswordVerification({repository,hmacKey,clock=Date.now}){
 need(Buffer.isBuffer(hmacKey)&&hmacKey.length===32&&['reserve','credential','denied'].every(k=>typeof repository?.[k]==='function')&&typeof clock==='function');
 const key=Buffer.from(hmacKey),dummyHash=await hashPassword(randomBytes(32).toString('base64url'));
 const digest=(scope,value)=>createHmac('sha256',key).update('civilization-auth-v1\0').update(scope).update('\0').update(value,'utf8').digest('hex');
 async function verify(input,source,correlation){
  if(!input||!validText(input.loginIdentifier,128)||/^\s*$/.test(input.loginIdentifier)||/^ | $/.test(input.loginIdentifier)||!validText(input.password,1024)||Buffer.byteLength(input.password,'utf8')>1024)return Object.freeze({status:'invalid'});
  need(validText(source,512)&&!/^\s*$/.test(source)&&uuid(correlation));
  const identifier=input.loginIdentifier;
  if(await repository.reserve('login',digest('source',source),digest('identifier',identifier))!==true)return Object.freeze({status:'limited'});
  const row=await repository.credential(identifier);
  if(row!==null)need(row&&uuid(row.account_id)&&uuid(row.identity_credential_id)&&typeof row.password_hash==='string'&&row.password_hash.length<=256);
  const ok=await verifyPassword(input.password,row?.password_hash??dummyHash);
  if(!row||!ok){await repository.denied(correlation);return Object.freeze({status:'denied'})}
  const verified=clock();need(Number.isSafeInteger(verified)&&verified>0);
  return Object.freeze({status:'verified',account_id:row.account_id,identity_credential_id:row.identity_credential_id,credential_sha256:hash(row.password_hash),verified_at:new Date(verified).toISOString()});
 }
 // Recovery proof is private and must be consumed by a DB boundary which rechecks
 // account, exact credential digest and recovery target. This is not that DB boundary.
 async function prove(input,source){const correlation=randomUUID(),v=await verify(input,source,correlation);if(v.status!=='verified')return v;return Object.freeze({...v,method:'password',correlation_id:correlation,evidence_hash:hash(JSON.stringify(['civilization-password-recovery-proof-v1',correlation,v.account_id,v.identity_credential_id,v.credential_sha256,v.verified_at]))})}
 return Object.freeze({verify,prove});
}
