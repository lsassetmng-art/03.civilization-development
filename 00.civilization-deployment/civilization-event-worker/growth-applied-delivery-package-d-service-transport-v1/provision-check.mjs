// Supervisor-only, read-only preflight. Never emits a password or private key.
import {openSync,closeSync,fstatSync,readFileSync,constants} from 'node:fs';
import {createHash} from 'node:crypto';
import {protectedParent} from '../growth-applied-delivery-package-d-signer-process-v1/local-path.mjs';
import {roleNames} from './role-ipc.mjs';
const need=x=>{if(!x)throw Error('R37D_ROLE_PROVISION_DENIED')};
const exact=(v,ks)=>{need(v&&Object.getPrototypeOf(v)===Object.prototype&&Object.keys(v).sort().join(',')===ks.slice().sort().join(','));return v};
const digest=x=>createHash('sha256').update(x).digest('hex');
export function checkRoleTopology(input){
 const a=exact(input,roleNames),entries=roleNames.map(k=>{const c=exact(a[k],['role','endpoint','database']),e=exact(c.endpoint,['path','uid','gid']),d=exact(c.database,['host','port','database','user','password','ca']);need(c.role===k&&Number.isInteger(e.uid)&&e.uid>0&&Number.isInteger(e.gid)&&e.gid>0&&typeof e.path==='string'&&e.path.startsWith('/')&&Buffer.byteLength(e.path)<104&&typeof d.host==='string'&&/^[A-Za-z0-9.-]+$/.test(d.host)&&Number.isInteger(d.port)&&d.port>0&&d.port<=65535&&typeof d.database==='string'&&/^[A-Za-z0-9_-]+$/.test(d.database)&&typeof d.user==='string'&&/^[a-z_][a-z0-9_]*$/.test(d.user)&&typeof d.password==='string'&&d.password.length>0&&d.password.length<=16384&&typeof d.ca==='string'&&d.ca.length>0);return {k,e,d}});
 for(const field of ['uid','gid','path'])need(new Set(entries.map(x=>x.e[field])).size===6);for(const field of ['user','password'])need(new Set(entries.map(x=>x.d[field])).size===6);
 const loc=d=>JSON.stringify([d.host,d.port,d.database,digest(d.ca)]),p=a.issuer.database,c=a.peer.database;need(loc(p)===loc(a.dispatch.database)&&loc(p)===loc(a.persona_reader.database)&&loc(c)===loc(a.relay.database)&&loc(c)===loc(a.civilization_reader.database));need((p.host!==c.host||p.port!==c.port)&&p.database!==c.database&&digest(p.ca)!==digest(c.ca));
 return Object.freeze(Object.fromEntries(entries.map(({k,e})=>[k,Object.freeze({...e})])));
}
export function inspectRoleConfigFiles(files){need(process.getuid()===0);const a=exact(files,roleNames),configs={};for(const k of roleNames){const v=exact(a[k],['path','uid','gid']);protectedParent(v.path,v.uid,v.gid,0o700);const fd=openSync(v.path,constants.O_RDONLY|constants.O_NOFOLLOW|constants.O_NONBLOCK);try{const st=fstatSync(fd);need(st.isFile()&&st.uid===v.uid&&st.gid===v.gid&&(st.mode&0o7777)===0o600&&st.nlink===1&&st.size>0&&st.size<=65536);const raw=readFileSync(fd);try{const c=JSON.parse(raw);need(c.endpoint.uid===v.uid&&c.endpoint.gid===v.gid);configs[k]=c}finally{raw.fill(0)}}finally{closeSync(fd)}}return checkRoleTopology(configs)}
