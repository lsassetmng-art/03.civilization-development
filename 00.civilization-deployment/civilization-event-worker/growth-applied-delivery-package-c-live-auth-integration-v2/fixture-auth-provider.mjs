// Disposable test provider, deliberately not Supabase Auth or a production identity source.
import assert from 'node:assert/strict';
import {createHmac,randomBytes,timingSafeEqual} from 'node:crypto';
import {createServer} from 'node:https';
const uuid=/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/;
const now=()=>Math.floor(Date.now()/1000),enc=x=>Buffer.from(JSON.stringify(x)).toString('base64url');
export async function createFixtureAuthProvider({key,cert}){
 const secret=randomBytes(32),apiKey='sb_publishable_'+randomBytes(24).toString('hex'),sessions=new Map();let issuer,closed=false,verified=0;
 const mac=x=>createHmac('sha256',secret).update(x).digest();
 const server=createServer({key,cert},(req,res)=>{try{assert(!closed&&req.method==='GET'&&req.url==='/auth/v1/user'&&req.headers.apikey===apiKey);const parts=req.headers.authorization?.match(/^Bearer ([A-Za-z0-9_-]+\.[A-Za-z0-9_-]+\.[A-Za-z0-9_-]+)$/)?.[1].split('.');assert(parts?.length===3);const raw=Buffer.from(parts[2],'base64url'),expected=mac(parts.slice(0,2).join('.'));assert(raw.toString('base64url')===parts[2]&&raw.length===expected.length&&timingSafeEqual(raw,expected));const body=JSON.parse(Buffer.from(parts[1],'base64url'));assert(body.iss===issuer&&body.iat<=now()&&body.exp>now()&&sessions.get(body.session_id)===body.sub);verified++;res.writeHead(200,{'content-type':'application/json'});res.end(JSON.stringify({id:body.sub,is_anonymous:false}));}catch{res.writeHead(401,{'content-type':'application/json'});res.end('{}')}});
 await new Promise((resolve,reject)=>{server.once('error',reject);server.listen(0,'127.0.0.1',resolve)});issuer='https://127.0.0.1:'+server.address().port+'/auth/v1';
 return Object.freeze({authConfig:Object.freeze({issuer,apiKey,ca:cert,timeoutMs:5000}),register(sub,sid){assert(!closed&&uuid.test(sub)&&uuid.test(sid)&&!sessions.has(sid));sessions.set(sid,sub)},token(sub,sid,aal='aal2'){assert(!closed&&sessions.get(sid)===sub&&['aal1','aal2'].includes(aal));const t=now(),raw=enc({alg:'HS256',typ:'JWT'})+'.'+enc({iss:issuer,aud:'authenticated',role:'authenticated',is_anonymous:false,sub,session_id:sid,aal,iat:t-1,exp:t+600});return raw+'.'+mac(raw).toString('base64url')},revoke(sid){sessions.delete(sid)},verified:()=>verified,async close(){if(closed)return;closed=true;sessions.clear();secret.fill(0);await new Promise(resolve=>server.close(resolve))}});
}
