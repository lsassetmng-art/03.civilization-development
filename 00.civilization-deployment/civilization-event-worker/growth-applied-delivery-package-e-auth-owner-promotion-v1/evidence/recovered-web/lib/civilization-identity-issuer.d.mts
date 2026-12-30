import type {
  IssuedIdentity
} from './auth-password-service.mjs';

export const IDENTITY_ISSUANCE_POLICY:Readonly<{
  identityScope:'civilization';
  requesterScope:'self_registration';
  format:'uuid-v4';
  governingBasis:string;
  sourceStateVersion:1;
}>;

export function isNewCivilizationIdentity(
  value:unknown
):boolean;

export function issueCivilizationIdentity(
  input:{correlationId:string}
):Promise<Readonly<IssuedIdentity>>;
