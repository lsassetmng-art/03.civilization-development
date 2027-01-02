// Test-only provider: RSA-signed ID token, no real provider credentials or network.
import {generateKeyPairSync,sign,createHash} from 'node:crypto';
import {createOAuthRecoveryOwner} from './oauth-recovery-owner.mjs';
const {publicKey,privateKey}=generateKeyPairSync('rsa',{modulusLength:2048});
const jwk={...publicKey.export({format:'jwk'}),kid:'test-key',alg:'RS256',use:'sig'};
export const hash=v=>createHash('sha256').update(v).digest('hex');
const enc=x=>Buffer.from(JSON.stringify(x)).toString('base64url');
export function fixture(approval,{provider='google',subject='test-subject',stale=false}={}){
 const flows=new Map();let current,now=()=>Math.floor(Date.now()/1000);let network=0;
 const config={origin:'https://auth.example.test',google:{client_id:'google-fixture',client_secret:'fixture-only'},yahoo:{client_id:'yahoo-fixture',client_secret:'fixture-only'},ttl_seconds:3600};
 const flowStore={async put(f){current=f;flows.set(f.state_sha256,f);return true},async take(x){const f=flows.get(x.state_sha256);if(!f||f.provider!==x.provider||f.browser_binding!==x.browser_binding)return null;flows.delete(x.state_sha256);return f}};
 const owner=createOAuthRecoveryOwner({config,flowStore,approval,clock:now,fetcher:async(url,o)=>{network++;if(o.method==='GET')return Response.json({keys:[jwk]});const header={alg:'RS256',kid:jwk.kid},claims={iss:provider==='google'?'https://accounts.google.com':'https://auth.login.yahoo.co.jp/yconnect/v2',aud:config[provider].client_id,sub:subject,nonce:current.nonce,iat:now(),exp:now()+300,auth_time:current.created-(stale?1:0)};const msg=enc(header)+'.'+enc(claims);return Response.json({id_token:msg+'.'+sign('RSA-SHA256',Buffer.from(msg),privateKey).toString('base64url'),access_token:'test-only',token_type:'Bearer'})}});
 return {owner,network:()=>network,async begin(scope){const r=await owner.start(scope,provider);const url=new URL(r.authorization_url);return {provider,state:url.searchParams.get('state'),code:'fixture-code'}},async prove(scope){const input=await this.begin(scope);return owner.authorize(scope,input)}};
}
