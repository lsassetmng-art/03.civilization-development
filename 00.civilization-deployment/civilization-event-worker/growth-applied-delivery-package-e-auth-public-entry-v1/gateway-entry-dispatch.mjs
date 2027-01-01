// This adapter is for the trusted proxy process. peerAddress is transport metadata, not a request header.
import {createGatewayProofProducer,replaceIngressProof} from '../growth-applied-delivery-package-e-auth-coordination-v1/gateway-proof.mjs';
import {createEntryProofProducer,ENTRY_PROOF} from './entry-proof.mjs';
import {timingSafeEqual} from 'node:crypto';
const entry=new Set(['/api/civilization/auth/epoch/challenge','/api/civilization/auth/epoch/bootstrap']);
const need=x=>{if(!x)throw Error('AUTH_PUBLIC_GATEWAY_HOLD')};
export function createPublicGatewayDispatch({origin,proofKey,entryProofKey,sourceKey,ownerHttp,entryHttp,clock=()=>Math.floor(Date.now()/1000)}){
 const keys=[proofKey,entryProofKey,sourceKey];need(keys.every(k=>Buffer.isBuffer(k)&&k.length===32)&&keys.every((k,i)=>keys.slice(0,i).every(p=>!timingSafeEqual(k,p)))&&typeof ownerHttp?.dispatch==='function'&&typeof entryHttp?.dispatch==='function');
 const existing=createGatewayProofProducer({origin,proofKey,sourceKey,clock}),next=createEntryProofProducer({origin,proofKey:entryProofKey,sourceKey,clock});
 return Object.freeze({async dispatch({request,rawTarget,peerAddress}){try{const u=new URL(request.url);need(u.origin===origin&&!u.hash&&rawTarget===u.pathname+u.search&&Buffer.byteLength(rawTarget)<=8192);const h=new Headers(request.headers);need(!h.has('connection')&&!h.has('upgrade')&&!h.has('transfer-encoding')&&!h.has('proxy-authorization'));for(const n of [...h.keys()])if(n==='host'||n==='forwarded'||n.startsWith('x-forwarded-')||n==='x-real-ip'||n==='cf-connecting-ip'||n.startsWith('x-civilization-auth-ingress-')||n.startsWith('x-civilization-auth-entry-')||['connection','keep-alive','proxy-authenticate','proxy-authorization','te','trailer','transfer-encoding','upgrade'].includes(n))h.delete(n);
  // Machine handoff routes are NOT admitted by either proof producer.
  const useEntry=entry.has(u.pathname);const p=(useEntry?next:existing).mint({method:request.method,target:rawTarget,peerAddress});const headers=useEntry?(h.set(ENTRY_PROOF,p),h):replaceIngressProof(h,p);const clean=new Request(request,{headers});return await (useEntry?entryHttp:ownerHttp).dispatch(clean);
 }catch{return new Response(JSON.stringify({ok:false,code:'AUTH_PUBLIC_GATEWAY_HOLD'}),{status:503,headers:{'Content-Type':'application/json; charset=utf-8','Cache-Control':'private, no-store, max-age=0','Referrer-Policy':'no-referrer'}})}}})
}
