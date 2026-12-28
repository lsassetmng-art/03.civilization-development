// Only trusted deployment composition. All normal/recovery execution through this factory
// uses the two pinned process endpoints; there is no private key or supplied sign function.
import {types} from 'node:util';
import {lstatSync} from 'node:fs';
import {createDedicatedStageRuntime} from '../growth-applied-delivery-package-c-dedicated-transport-v1/runtime.mjs';
import {createFenceVerifier} from '../growth-applied-delivery-package-c-destination-fence-v1/fence.mjs';
import {createIsolatedSigningPort} from './issuer-adapter.mjs';
import {protectedParent,safeEnvironment} from './local-path.mjs';
const need=x=>{if(!x)throw Error('R37D_ISOLATED_RUNTIME_DENIED')};
const exact=(o,ks)=>{need(o&&typeof o==='object'&&!types.isProxy(o)&&Object.getPrototypeOf(o)===Object.prototype&&Reflect.ownKeys(o).length===ks.length);return Object.freeze(Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(o,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]})))};
export function createIsolatedStageRuntime(input){
 const a=exact(input,['commandConfig','manifestSha256','authConfig','configs','recoveryConfigs','destinations','endpoints','Client','clock']);const ds=exact(a.destinations,['persona','civilization']),es=exact(a.endpoints,['persona','civilization']);need(process.getuid?.()>0&&process.getgid?.()>0&&safeEnvironment());
 const endpoints=Object.fromEntries(Object.entries(es).map(([side,e])=>[side,exact(e,['path','uid','gid','timeoutMs'])]));const p=endpoints.persona,c=endpoints.civilization;
 need(p.uid!==c.uid&&p.gid!==c.gid&&p.path!==c.path&&[p,c].every(e=>e.uid!==process.getuid()&&e.gid!==process.getgid()));const groups=new Set([process.getgid(),p.gid,c.gid]);need(process.getgroups().every(g=>groups.has(g))&&process.getgroups().includes(p.gid)&&process.getgroups().includes(c.gid));
 const signers=Object.fromEntries(['persona','civilization'].map(side=>{const d=exact(ds[side],['deployment','destination','permit_public_key_base64','control_public_key_base64']),e=endpoints[side];need(d.deployment===a.commandConfig.deployment&&d.destination===side);createFenceVerifier(d);protectedParent(e.path,e.uid,e.gid,0o750);const st=lstatSync(e.path);need(st.isSocket()&&st.uid===e.uid&&st.gid===e.gid&&(st.mode&0o7777)===0o660);return [side,createIsolatedSigningPort({trustedConfig:{deployment:d.deployment,destination:side,permit_public_key_base64:d.permit_public_key_base64},endpoint:e})]}));
 return createDedicatedStageRuntime({commandConfig:a.commandConfig,manifestSha256:a.manifestSha256,authConfig:a.authConfig,configs:a.configs,recoveryConfigs:a.recoveryConfigs,destinations:ds,signers,Client:a.Client,clock:a.clock});
}
