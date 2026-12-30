// Startup only. No listener in web and no runtime configuration from request.
import {exact,need} from './ipc-protocol.mjs';
import {listenStagePort} from './stage-ipc.mjs';
import {createDStageExecutor} from '../growth-applied-delivery-package-e-private-composition-v1/d-executor.mjs';
export async function listenDStageService(input){const a=exact(input,['endpoint','executorConfig']);const e=exact(a.endpoint,['path','uid','gid','clientUid','clientGid']);const endpoints=[...Object.values(a.executorConfig.roleEndpoints),...Object.values(a.executorConfig.signerEndpoints)];need(endpoints.length===8&&endpoints.every(x=>x.uid!==e.clientUid&&x.gid!==e.clientGid&&x.gid!==e.gid&&x.path!==e.path));const d=createDStageExecutor(a.executorConfig);return listenStagePort(e,d)}
