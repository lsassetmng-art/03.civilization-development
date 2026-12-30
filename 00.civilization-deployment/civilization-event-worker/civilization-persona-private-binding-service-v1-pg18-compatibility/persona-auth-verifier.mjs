// Private server port. A successful response is NOT an operation admission.
import {request} from 'node:https';
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/;
const jwtPart=/^[A-Za-z0-9_-]+$/;
const fail=code=>new Error(code);
const denied=()=>fail('PERSONA_AUTH_DENIED');
const unavailable=()=>fail('PERSONA_AUTH_UNAVAILABLE');
const obj=x=>x!==null&&typeof x==='object'&&!Array.isArray(x);
function decode(s){
 if(!jwtPart.test(s))throw denied();
 const b=Buffer.from(s,'base64url');
 if(b.toString('base64url')!==s)throw denied();
 try{return JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(b));}catch{throw denied();}
}
function tokenParts(token){
 if(typeof token!=='string'||token.length>16384)throw denied();
 const p=token.split('.');
 if(p.length!==3||p.some(x=>!jwtPart.test(x)))throw denied();
 const h=decode(p[0]),c=decode(p[1]);
 if(!obj(h)||!obj(c)||!['HS256','RS256','ES256'].includes(h.alg)||Object.hasOwn(h,'crit'))throw denied();
 return c;
}
function windowOk(c){
 const now=Math.floor(Date.now()/1000);
 return Number.isSafeInteger(c.iat)&&Number.isSafeInteger(c.exp)&&c.iat>0&&c.iat<=now&&c.exp>now&&c.exp>c.iat&&(!Object.hasOwn(c,'nbf')||(Number.isSafeInteger(c.nbf)&&c.nbf<=now));
}
function claims(token,issuer){
 const c=tokenParts(token);
 if(c.iss!==issuer||c.role!=='authenticated'||c.aud!=='authenticated'||c.is_anonymous!==false||typeof c.sub!=='string'||!uuid.test(c.sub)||typeof c.session_id!=='string'||!uuid.test(c.session_id)||!['aal1','aal2'].includes(c.aal)||!windowOk(c))throw denied();
 return c;
}
function publicKey(k){
 if(typeof k!=='string'||k.length>16384)return false;
 if(/^sb_publishable_[A-Za-z0-9_-]{16,200}$/.test(k))return true;
 try{return tokenParts(k).role==='anon';}catch{return false;}
}
function fetchUser(endpoint,key,ca,timeout,token){
 return new Promise((resolve,reject)=>{
  let finished=false,req,timer;
  function finish(err,value){if(finished)return;finished=true;clearTimeout(timer);if(err)reject(err);else resolve(value);}
  function abort(){finish(unavailable());req?.destroy();}
  try{
   req=request(endpoint,{method:'GET',agent:false,rejectUnauthorized:true,ca,headers:{apikey:key,Authorization:'Bearer '+token,Accept:'application/json','Cache-Control':'no-store'}},res=>{
    res.on('error',abort);res.on('aborted',abort);
    if(res.statusCode!==200){finish([401,403].includes(res.statusCode)?denied():unavailable());res.destroy();return;}
    if(!/^application\/json(?:\s*;|$)/i.test(res.headers['content-type']||'')){abort();res.destroy();return;}
    const chunks=[];let size=0;
    res.on('data',b=>{size+=b.length;if(size>131072){abort();res.destroy();return;}chunks.push(b);});
    res.on('end',()=>{if(finished)return;try{finish(null,JSON.parse(new TextDecoder('utf-8',{fatal:true}).decode(Buffer.concat(chunks))));}catch{abort();}});
   });
   req.on('error',abort);timer=setTimeout(abort,timeout);req.end();
  }catch{abort();}
 });
}
export function createPersonaAuthVerifier({issuer,apiKey,ca,timeoutMs}={}){
 let u;
 try{u=new URL(issuer);}catch{throw fail('PERSONA_AUTH_CONFIG_INVALID');}
 if(typeof issuer!=='string'||u.protocol!=='https:'||u.username||u.password||u.pathname!=='/auth/v1'||u.search||u.hash||u.href!==issuer||!publicKey(apiKey)||!(typeof ca==='string'||Buffer.isBuffer(ca))||!ca.length||!Number.isSafeInteger(timeoutMs)||timeoutMs<250||timeoutMs>15000||process.env.NODE_TLS_REJECT_UNAUTHORIZED==='0')throw fail('PERSONA_AUTH_CONFIG_INVALID');
 const trust=Buffer.from(ca),endpoint=new URL(issuer+'/user');
 return Object.freeze({async verifyAccessToken(token){
  if(process.env.NODE_TLS_REJECT_UNAUTHORIZED==='0')throw unavailable();
  // Local decoding is only a rejection filter. Auth server verifies the exact token.
  const c=claims(token,issuer);
  const user=await fetchUser(endpoint,apiKey,trust,timeoutMs,token);
  if(!obj(user)||user.id!==c.sub||user.is_anonymous!==false||!windowOk(c))throw denied();
  // No bearer token, user metadata, password or authority flags leave this port.
  return Object.freeze({iss:c.iss,aud:c.aud,sub:c.sub,session_id:c.session_id,role:c.role,aal:c.aal,is_anonymous:false,iat:c.iat,exp:c.exp});
 }});
}
