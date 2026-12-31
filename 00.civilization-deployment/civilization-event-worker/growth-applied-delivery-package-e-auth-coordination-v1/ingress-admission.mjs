// Trusted gateway proof v2. No trust in X-Forwarded-For or browser-supplied identity.
import {createHash,createHmac,timingSafeEqual} from 'node:crypto';
const routes=Object.freeze({'/api/civilization/auth/login':['POST','login'], '/api/civilization/auth/signup':['POST','signup'], '/api/civilization/auth/logout':['POST','logout'], '/api/civilization/auth/session-identity':['GET','session'], '/api/civilization/auth/registration-documents':['GET','documents'], '/api/civilization/auth/continue':['GET','continue'], '/api/civilization/auth/oauth/start':['POST','oauth_start'], '/api/civilization/auth/oauth/callback/google':['GET','oauth_callback'], '/api/civilization/auth/oauth/callback/yahoo':['GET','oauth_callback']});
const deny=()=>Error('AUTH_INGRESS_V2_DENIED');
const need=x=>{if(!x)throw deny()};
export const INGRESS_HEADER='x-civilization-auth-ingress-v2';
export function createIngressVerifier({origin,key,clock=()=>Math.floor(Date.now()/1000)}){
 const u=new URL(origin);need(u.origin===origin&&u.protocol==='https:'&&Buffer.isBuffer(key)&&key.length===32&&typeof clock==='function');const secret=Buffer.from(key);
 return request=>{
  const url=new URL(request.url),r=routes[url.pathname],target=url.pathname+url.search;
  need(url.origin===origin&&!url.hash&&Array.isArray(r)&&r[0]===request.method&&Buffer.byteLength(target)<=8192&&(!url.search||['continue','oauth_callback'].includes(r[1])));
  const m=/^v2\.([1-9][0-9]{0,11})\.([0-9a-f]{64})\.([0-9a-f]{64})\.([0-9a-f]{64})$/.exec(request.headers.get(INGRESS_HEADER)??'');need(m);
  const issued=Number(m[1]),now=clock();need(Number.isSafeInteger(now)&&Number.isSafeInteger(issued)&&issued>=now-30&&issued<=now+5);
  const mac=createHmac('sha256',secret).update('civilization-ingress-proof-v2\0').update(JSON.stringify([origin,request.method,target,issued,m[2],m[3]])).digest();need(timingSafeEqual(mac,Buffer.from(m[4],'hex')));
  return Object.freeze({route:r[1],source:m[2],proof:createHash('sha256').update('civilization-ingress-nonce-v2\0').update(m[3]).digest('hex'),issued});
 };
}
export function createDistributedAdmission({verify,port}){
 need(typeof verify==='function'&&typeof port?.admit==='function');
 return async(request,operation)=>{try{const v=verify(request),wanted=({start:'oauth_start',callback:'oauth_callback'})[operation]??operation;need(v.route===wanted);return await port.admit(v)===true}catch{return false}};
}
