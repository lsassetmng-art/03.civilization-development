import { randomUUID } from 'node:crypto';

const UUID_V4=
  /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;

const RESERVED_SYSTEM_ID=
  '00000000-0000-4000-8000-000000000001';

export const IDENTITY_ISSUANCE_POLICY=Object.freeze({
  identityScope:'civilization',
  requesterScope:'self_registration',
  format:'uuid-v4',
  governingBasis:
    '0300908_CIVILIZATION_IDENTITY_ISSUANCE_RECORD_MODEL:password-registration:v1',
  sourceStateVersion:1
});

export function isNewCivilizationIdentity(value){
  return typeof value==='string' &&
    UUID_V4.test(value) &&
    value!==RESERVED_SYSTEM_ID;
}

// Generates a candidate only.
// Authoritative issuance occurs when the database
// commits registration and its issuance record.
export async function issueCivilizationIdentity({
  correlationId
}={}){
  if(
    typeof correlationId!=='string' ||
    !UUID_V4.test(correlationId)
  ){
    throw new Error('AUTH_ISSUANCE_CORRELATION_INVALID');
  }

  let civilizationId;

  do{
    civilizationId=randomUUID();
  }while(!isNewCivilizationIdentity(civilizationId));

  return Object.freeze({
    civilizationId,
    issuanceRef:correlationId,
    governingBasis:
      IDENTITY_ISSUANCE_POLICY.governingBasis,
    sourceStateVersion:
      IDENTITY_ISSUANCE_POLICY.sourceStateVersion
  });
}
