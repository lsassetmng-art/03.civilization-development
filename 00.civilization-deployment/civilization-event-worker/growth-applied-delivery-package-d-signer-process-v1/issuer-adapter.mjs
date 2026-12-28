import {createClaimBoundSigningPort} from '../growth-applied-delivery-package-d-claim-bound-signer-v1/claim-bound-signer.mjs';
import {createSignerIpcClient} from './signer-ipc.mjs';
// Only public pin and local socket metadata are supplied to the issuer.
export function createIsolatedSigningPort({trustedConfig,endpoint}={}){return createClaimBoundSigningPort({trustedConfig,requestSignature:createSignerIpcClient(endpoint)})}
