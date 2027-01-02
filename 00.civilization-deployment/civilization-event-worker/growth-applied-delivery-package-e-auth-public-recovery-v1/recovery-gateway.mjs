import {createGatewayProofProducer,replaceIngressProof} from './recovery-proof-producer.mjs';
import {recoveryRoute} from './recovery-routes.mjs';
const need=x=>{if(!x)throw Error('AUTH_RECOVERY_GATEWAY_HOLD')};
export function createRecoveryPublicGateway({origin,proofKey,sourceKey,existingGateway,recoveryHttp,clock}){
 need(typeof existingGateway?.dispatch==='function'&&typeof recoveryHttp?.dispatch==='function');
 const producer=createGatewayProofProducer({origin,proofKey,sourceKey,clock});
 return Object.freeze({async dispatch(input){try{const {request,rawTarget,peerAddress}=input,u=new URL(request.url);need(u.origin===origin&&!u.hash&&rawTarget===u.pathname+u.search&&Buffer.byteLength(rawTarget)<=8192);
  if(!recoveryRoute(u.pathname))return existingGateway.dispatch(input);
  const h=new Headers(request.headers);need(!['connection','upgrade','transfer-encoding','proxy-authorization'].some(k=>h.has(k)));
  for(const k of [...h.keys()])if(k==='host'||k==='forwarded'||k.startsWith('x-forwarded-')||k==='x-real-ip'||k==='cf-connecting-ip'||k.startsWith('x-civilization-auth-ingress-')||k.startsWith('x-civilization-auth-entry-')||['keep-alive','proxy-authenticate','te','trailer'].includes(k))h.delete(k);
  const proof=producer.mint({method:request.method,target:rawTarget,peerAddress});return await recoveryHttp.dispatch(new Request(request,{headers:replaceIngressProof(h,proof)}));
 }catch{return new Response(null,{status:503,headers:{'Cache-Control':'private, no-store','Referrer-Policy':'no-referrer'}})}}});
}
