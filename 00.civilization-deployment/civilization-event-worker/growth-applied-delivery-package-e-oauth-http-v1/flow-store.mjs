// OAuth flow contract; no plaintext nonce/verifier at rest. Server-only.
import {createCipheriv,createDecipheriv,randomBytes} from 'node:crypto';
import {types} from 'node:util';
const deny=()=>Error('OAUTH_FLOW_HOLD');
const need=x=>{if(!x)throw deny()};
const exact=(x,ks)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return[k,d.value]})))};
const hex=x=>typeof x==='string'&&/^[a-f0-9]{64}$/.test(x);
const opaque=x=>typeof x==='string'&&/^[A-Za-z0-9_-]{43}$/.test(x)&&Buffer.from(x,'base64url').toString('base64url')===x;
const keyid=x=>typeof x==='string'&&/^[A-Za-z0-9_-]{1,64}$/.test(x);
const sel=['provider','browser_binding','state_sha256'];
const meta=[...sel,'previous_token_hash','created','expires'];
const keys=[...meta,'nonce','verifier'];
const stored=[...meta,'key_id','sealed'];
const pick=(x,k)=>Object.fromEntries(k.map(n=>[n,x[n]]));
function selector(v){need(['google','yahoo'].includes(v.provider)&&hex(v.browser_binding)&&hex(v.state_sha256));return v}
function metadata(v){selector(v);need((v.previous_token_hash===null||hex(v.previous_token_hash))&&Number.isSafeInteger(v.created)&&v.created>0&&v.created<=253402300499&&v.expires===v.created+300);return v}
const aad=(m,k)=>Buffer.from(JSON.stringify(['civilization-oauth-flow-v1',...meta.map(n=>m[n]),k]));
export function createEncryptedFlowStore(input){
 const c=exact(input,['port','activeKeyId','keys','clock']);need(typeof c.port?.put==='function'&&typeof c.port?.take==='function'&&typeof c.clock==='function'&&keyid(c.activeKeyId)&&Array.isArray(c.keys)&&c.keys.length>=1&&c.keys.length<=4);const keyring=new Map();for(const item of c.keys){const x=exact(item,['id','key']);need(keyid(x.id)&&!keyring.has(x.id)&&Buffer.isBuffer(x.key)&&x.key.length===32);keyring.set(x.id,Buffer.from(x.key))}need(keyring.has(c.activeKeyId));const t=()=>{const n=c.clock();need(Number.isSafeInteger(n)&&n>0);return n};
 return Object.freeze({async put(input){try{const f=metadata(exact(input,keys)),now=t();need(f.created<=now&&now-f.created<=30&&f.expires>now&&opaque(f.nonce)&&opaque(f.verifier)&&f.nonce!==f.verifier);const m=pick(f,meta),iv=randomBytes(12),id=c.activeKeyId,cipher=createCipheriv('aes-256-gcm',keyring.get(id),iv);cipher.setAAD(aad(m,id));const bytes=Buffer.concat([cipher.update(f.nonce+'.'+f.verifier,'ascii'),cipher.final()]);const sealed=Buffer.concat([iv,bytes,cipher.getAuthTag()]).toString('hex');need(await c.port.put(Object.freeze({...m,key_id:id,sealed}))===true);return true}catch{throw deny()}},async take(input){try{const s=selector(exact(input,sel)),before=t();const row=await c.port.take(s);if(row===null)return null;const r=metadata(exact(row,stored));const now=t();need(now>=before&&r.created<=now&&now<r.expires&&sel.every(k=>s[k]===r[k])&&keyring.has(r.key_id)&&typeof r.sealed==='string'&&/^[a-f0-9]{230}$/.test(r.sealed));const b=Buffer.from(r.sealed,'hex'),dec=createDecipheriv('aes-256-gcm',keyring.get(r.key_id),b.subarray(0,12));dec.setAAD(aad(r,r.key_id));dec.setAuthTag(b.subarray(99));const plain=Buffer.concat([dec.update(b.subarray(12,99)),dec.final()]).toString('ascii');const parts=plain.split('.');need(parts.length===2&&parts.every(opaque)&&parts[0]!==parts[1]);return Object.freeze({...pick(r,meta),nonce:parts[0],verifier:parts[1]})}catch{throw deny()}}});
}
