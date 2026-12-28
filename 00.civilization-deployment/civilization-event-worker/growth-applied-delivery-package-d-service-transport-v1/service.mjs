// Each worker owns exactly one role's DB credentials; no DB password crosses IPC.
import {openSync,closeSync,fstatSync,readFileSync,constants} from 'node:fs';
import {protectedParent,safeEnvironment} from '../growth-applied-delivery-package-d-signer-process-v1/local-path.mjs';
import {createRecoveryReader} from '../growth-applied-delivery-package-c-recovery-reader-v1/recovery-reader.mjs';
import {openRoleTransaction} from './role-db.mjs';
import {listenRole,roleNames} from './role-ipc.mjs';
const need=x=>{if(!x)throw Error('R37D_ROLE_CONFIG_DENIED')};
const keys=(v,ks)=>{need(v&&Object.getPrototypeOf(v)===Object.prototype&&Object.keys(v).sort().join(',')===ks.slice().sort().join(','));return v};
export async function startRoleService({configPath,Client}={}){const uid=process.getuid(),gid=process.getgid();need(uid>0&&gid>0&&safeEnvironment()&&process.getgroups().every(g=>g===gid)&&typeof Client==='function');protectedParent(configPath,uid,gid,0o700);const fd=openSync(configPath,constants.O_RDONLY|constants.O_NOFOLLOW|constants.O_NONBLOCK);let c;try{const st=fstatSync(fd);need(st.isFile()&&st.uid===uid&&st.gid===gid&&(st.mode&0o7777)===0o600&&st.nlink===1&&st.size>0&&st.size<=65536);c=keys(JSON.parse(readFileSync(fd)),['role','endpoint','database'])}finally{closeSync(fd)}
 need(roleNames.includes(c.role)&&c.endpoint.uid===uid&&c.endpoint.gid===gid);keys(c.database,['host','port','database','user','password','ca']);
 return listenRole({role:c.role,endpoint:c.endpoint,open:async()=>c.role.endsWith('_reader')?createRecoveryReader(c.role.slice(0,-7),{config:c.database,Client}):openRoleTransaction(c.role,c.database,Client)});
}
