import {createHmac,randomBytes,timingSafeEqual} from 'node:crypto';
export const EPOCH_COOKIE='__Host-civilization_auth_epoch_v1';
export const OPERATION_HEADER='x-civilization-auth-operation-v1';
const opaque=x=>typeof x==='string'&&/^[A-Za-z0-9_-]{43}$/.test(x)&&Buffer.from(x,'base64url').toString('base64url')===x;
const need=x=>{if(!x)throw Error('AUTH_EPOCH_HOLD')};
export function cookieValue(request,name){
 const h=request.headers.get('cookie')??'';need(Buffer.byteLength(h)<=16384);
 const values=[];for(const part of h.split(';')){const p=part.trim(),i=p.indexOf('=');if(i>=0&&p.slice(0,i).trim()===name){need(p.slice(0,i)===name);values.push(p.slice(i+1))}}
 need(values.length<=1);return values[0]??null;
}
export function createBrowserEpoch({origin,key,clock=()=>Math.floor(Date.now()/1000)}){
 const u=new URL(origin);need(u.protocol==='https:'&&u.origin===origin&&Buffer.isBuffer(key)&&key.length===32&&typeof clock==='function');const secret=Buffer.from(key);
 const now=()=>{const t=clock();need(Number.isSafeInteger(t)&&t>0);return t};
 const mac=(scope,parts)=>createHmac('sha256',secret).update(JSON.stringify(['civilization-browser-epoch-v1',origin,scope,...parts])).digest();
 const epoch=t=>mac('epoch',[t]).toString('hex');
 function open(value){need(typeof value==='string'&&value.length<=150);const [version,token,expiry,signature,...extra]=value.split('.');need(version==='v1'&&opaque(token)&&/^[1-9][0-9]{0,11}$/.test(expiry)&&opaque(signature)&&extra.length===0);const e=Number(expiry),n=now();need(e>n&&e<=n+86400&&timingSafeEqual(mac('cookie',[token,expiry]),Buffer.from(signature,'base64url')));return epoch(token)}
 function requireRequest(request){need(new URL(request.url).origin===origin);return open(cookieValue(request,EPOCH_COOKIE))}
 return Object.freeze({mint(){const token=randomBytes(32).toString('base64url'),expiry=String(now()+86400),value=['v1',token,expiry,mac('cookie',[token,expiry]).toString('base64url')].join('.');return Object.freeze({epoch:epoch(token),cookie:`${EPOCH_COOKIE}=${value}; Path=/; Max-Age=86400; Secure; HttpOnly; SameSite=Lax`})},requireRequest,attempt(e,kind,operation){need(/^[a-f0-9]{64}$/.test(e)&&['password','signup','oauth'].includes(kind)&&opaque(operation));return mac('attempt',[e,kind,operation]).toString('hex')},oauthBinding(e,binding){need(/^[a-f0-9]{64}$/.test(e)&&/^[a-f0-9]{64}$/.test(binding));return mac('oauth-binding',[e,binding]).toString('hex')}});
}
