// Independent approval authority and cookie owner. Neither exposes a public route.
import {createHash,randomBytes} from 'node:crypto';
import {createBrowserEpoch,cookieValue,EPOCH_COOKIE} from './browser-epoch.original.mjs';
const SESSION_COOKIE='__Host-civilization_auth_session_v1';
const need=x=>{if(!x)throw Error('AUTH_EPOCH_AUTHORITY_HOLD')};
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const opaque=x=>typeof x==='string'&&/^[A-Za-z0-9_-]{43}$/.test(x)&&Buffer.from(x,'base64url').toString('base64url')===x;
const hash=s=>createHash('sha256').update('civilization-epoch-approval-v1\0').update(s).digest('hex');
const mode=(m,p)=>need(m==='first'?p===null:['rotate','replace_ready'].includes(m)&&hex(p));
// This factory belongs to an independent owner process, not the web process.
// Its caller must already have independently approved the exact evidence digest and predecessor.
export function createEpochApprovalAuthority({port}){
 need(typeof port?.approve==='function'&&typeof port?.inspect==='function');return Object.freeze({async inspect(evidenceHash){need(hex(evidenceHash));return port.inspect(evidenceHash)},async approve({evidenceHash,mode:m,previous}){mode(m,previous);need(hex(evidenceHash));const secret=randomBytes(32).toString('base64url');need(await port.approve({approvalHash:hash(secret),evidenceHash,mode:m,previous})===true);return secret}});
}
// The approval secret and predecessor come only from a private authorized channel.
// Never take them from a browser request body, headers, URL or storage.
export function createEpochCookieOwner({origin,key,port,clock}){
 need(typeof port?.consume==='function');const codec=createBrowserEpoch({origin,key,clock});return Object.freeze({async issue({request,approvalSecret,mode:m,previous}){
 mode(m,previous);need(opaque(approvalSecret)&&request.method==='POST'&&new URL(request.url).origin===origin&&request.headers.get('origin')===origin&&request.headers.get('sec-fetch-site')==='same-origin');
 need(cookieValue(request,SESSION_COOKIE)===null);const old=cookieValue(request,EPOCH_COOKIE);
 if(m==='first'||m==='replace_ready')need(old===null);else if(old!==null)need(codec.requireRequest(request)===previous);
 const next=codec.mint();need(await port.consume({approvalHash:hash(approvalSecret),mode:m,previous,successor:next.epoch})===true);return next.cookie;
 }});
}
