// Private composition of independently obtained owner reads. Not admission or execution.
import {types} from 'node:util';
import {verifyActiveExecutionKey} from '../growth-applied-delivery-package-b-key-boundary-v1/key-boundary.mjs';
import {verifyNormalOperation,verifyRecoveryGrant,verifyRecoveryOperation} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
const roles=Object.freeze({consumer:'applied_delivery_consumer',recovery_authorizer:'applied_delivery_recovery_authorizer',recovery_executor:'applied_delivery_recovery_executor'});
const need=x=>{if(!x)throw Error('R37C_B_EXEC_READ_DENIED')};
function exact(x,ks){need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]}))}
function keys(expected,reads,names,now){const r=exact(reads,names);return Object.fromEntries(names.map(n=>{const p=expected.parties[n],x=exact(r[n],['appointment_id','key']);need(p&&x.appointment_id===p.appointment_id);return [n,verifyActiveExecutionKey(x.key,{deployment:expected.target.deployment,role_code:roles[n],binding_id:p.binding_id,civilization_id:p.civilization_id,persona_user_id:p.persona_user_id,spki_sha256:p.operation_key_sha256},now)]}))}
export function verifyNormalWithActiveReads(envelope,expected,reads,now){const k=keys(expected,reads,['consumer'],now);return verifyNormalOperation(envelope,expected,k.consumer,now)}
export function verifyRecoveryGrantWithActiveReads(grant,expected,reads,now){const k=keys(expected,reads,Object.keys(roles),now);return verifyRecoveryGrant(grant,expected,k.recovery_authorizer,now)}
export function verifyRecoveryWithActiveReads(grant,execution,expected,reads,now){const k=keys(expected,reads,Object.keys(roles),now);return verifyRecoveryOperation(grant,execution,expected,{authorizerPublicKey:k.recovery_authorizer,executorPublicKey:k.recovery_executor},now)}
