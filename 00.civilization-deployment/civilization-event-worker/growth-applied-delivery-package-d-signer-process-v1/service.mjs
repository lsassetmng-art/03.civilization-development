// Service entrypoint; no caller-provided key, body, database credentials or module path.
import {openSync,closeSync,fstatSync,readFileSync,constants} from 'node:fs';
import {createPrivateKey} from 'node:crypto';
import {protectedParent,safeEnvironment} from './local-path.mjs';
import {createClaimBoundSigner} from '../growth-applied-delivery-package-d-claim-bound-signer-v1/claim-bound-signer.mjs';
import {createSignerAdmissionPg} from '../growth-applied-delivery-package-d-claim-bound-signer-v1/admission-pg.mjs';
import {listenSigner} from './signer-ipc.mjs';
const need=x=>{if(!x)throw Error('R37D_SIGNER_CONFIG_DENIED')};
function secret(path,uid,gid){protectedParent(path,uid,gid,0o700);const fd=openSync(path,constants.O_RDONLY|constants.O_NOFOLLOW|constants.O_NONBLOCK);try{const s=fstatSync(fd);need(s.isFile()&&s.uid===uid&&s.gid===gid&&(s.mode&0o7777)===0o600&&s.nlink===1&&s.size>0&&s.size<=65536);return readFileSync(fd)}finally{closeSync(fd)}}
function keys(x,w){need(x&&Object.getPrototypeOf(x)===Object.prototype&&Object.keys(x).sort().join('|')===w.slice().sort().join('|'));return x}
export async function startSignerService({configPath,Client}={}){
 const uid=process.getuid?.(),gid=process.getgid?.();need(uid>0&&gid>0&&typeof Client==='function'&&safeEnvironment());
 const c=keys(JSON.parse(secret(configPath,uid,gid)),['uid','gid','socket','key_file','trusted','database']);need(c.uid===uid&&c.gid===gid);keys(c.trusted,['deployment','destination','permit_public_key_base64']);keys(c.database,['host','port','database','user','password','ca']);const raw=secret(c.key_file,uid,gid);let key;try{key=createPrivateKey(raw)}finally{raw.fill(0)}
 const admit=createSignerAdmissionPg({destination:c.trusted.destination,config:c.database,Client});const signer=createClaimBoundSigner({trustedConfig:c.trusted,privateKey:key,admit});return listenSigner({path:c.socket,signer,uid,gid});
}
