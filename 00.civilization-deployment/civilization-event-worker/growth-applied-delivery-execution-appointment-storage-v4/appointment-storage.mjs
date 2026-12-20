// Internal verified evidence adapter. No DB connection and no authority to grant or revoke.
import {createHash} from 'node:crypto';
import {verifyAppointmentEnvelope} from '../growth-applied-delivery-execution-authority-v1/execution-authority.mjs';
const sha=b=>createHash('sha256').update(b).digest('hex');
export function prepareAppointmentStorageEvidence(envelope, trustedConfig, now) {
  const result=verifyAppointmentEnvelope(envelope,trustedConfig,now);
  const {subject_operation_key_sha256,...legacyEvent}=result.event;
  const raw=Buffer.from(result.canonical_bytes_hex,'hex');
  const signature=Buffer.from(result.signature_hex,'hex');
  const event=Object.freeze({...legacyEvent,approval_sha256:sha(raw),evidence_sha256:result.signed_sha256});
  return Object.freeze({event,envelope:Object.freeze({body:result.body,signature:signature.toString('base64url')}),canonical_bytes_hex:result.canonical_bytes_hex,signature_hex:result.signature_hex,subject_operation_key_sha256,execution_authorized:false});
}
