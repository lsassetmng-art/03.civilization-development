// Private trusted transport boundary. Never accept peerAddress from request headers/body.
import {createHmac,randomBytes,timingSafeEqual} from 'node:crypto';
import {isIP} from 'node:net';
import {createIngressVerifier,INGRESS_HEADER} from './ingress-admission.mjs';
const need=v=>{if(!v)throw Error('AUTH_GATEWAY_PROOF_DENIED')};
const hmac=(key,domain,body)=>createHmac('sha256',key).update(domain+'\0').update(body).digest('hex');
function canonicalPeer(peer){
 need(typeof peer==='string'&&peer.length<=45&&!peer.includes('%')&&isIP(peer));
 if(isIP(peer)===4)return 'v4:'+peer;
 const ip=new URL('http://['+peer+']/').hostname.slice(1,-1);
 const mapped=/^::ffff:([a-f0-9]{1,4}):([a-f0-9]{1,4})$/.exec(ip);
 if(mapped){const a=parseInt(mapped[1],16),b=parseInt(mapped[2],16);return 'v4:'+[a>>8,a&255,b>>8,b&255].join('.')}
 return 'v6:'+ip;
}
export function createGatewayProofProducer({origin,proofKey,sourceKey,clock=()=>Math.floor(Date.now()/1000)}){
 need(Buffer.isBuffer(proofKey)&&proofKey.length===32&&Buffer.isBuffer(sourceKey)&&sourceKey.length===32&&!timingSafeEqual(proofKey,sourceKey)&&typeof clock==='function');
 const p=Buffer.from(proofKey),s=Buffer.from(sourceKey),verify=createIngressVerifier({origin,key:p,clock});
 // Returns only the new proof. The reverse-proxy adapter MUST strip all old proof headers,
 // forward this single value, and bind the same canonical target on its private owner transport.
 return Object.freeze({mint({method,target,peerAddress}){
  need(typeof method==='string'&&typeof target==='string'&&Buffer.byteLength(target)<=8192&&target.startsWith('/')&&!target.startsWith('//')&&!/[\x00-\x20\x7f\\#]/.test(target));
  const url=new URL(target,origin);need(url.origin===origin&&url.pathname+url.search===target);
  const now=clock();need(Number.isSafeInteger(now)&&now>0&&now<=999999999999);
  const source=hmac(s,'civilization-ingress-source-v2',canonicalPeer(peerAddress));
  const nonce=randomBytes(32).toString('hex');
  const mac=hmac(p,'civilization-ingress-proof-v2',JSON.stringify([origin,method,target,now,source,nonce]));
  const proof=`v2.${now}.${source}.${nonce}.${mac}`;
  verify(new Request(url,{method,headers:{[INGRESS_HEADER]:proof}}));
  return proof;
 }});
}
// Replace, never append. This helper is deliberately limited to proof headers: the
// actual private proxy still owns host/transport/hop-by-hop header handling.
export function replaceIngressProof(headers,proof){
 need(typeof proof==='string'&&/^v2\.[1-9][0-9]{0,11}(?:\.[a-f0-9]{64}){3}$/.test(proof));
 const h=new Headers(headers);h.delete('x-civilization-auth-ingress-v1');h.delete(INGRESS_HEADER);h.set(INGRESS_HEADER,proof);return h;
}
