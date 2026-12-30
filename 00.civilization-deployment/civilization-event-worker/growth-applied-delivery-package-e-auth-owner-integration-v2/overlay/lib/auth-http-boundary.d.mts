import type {
  PasswordAuthService
} from './auth-password-service.mjs';

export const AUTH_SESSION_COOKIE:
  '__Host-civilization_auth_session_v1';

export const AUTH_MAX_BODY_BYTES:32768;

export type AuthHttpHandler=
  (request:Request)=>Promise<Response>;

export function createAuthHttpHandlers(
  options:{
    service:PasswordAuthService;
    publicOrigin:string;
    getTrustedSource(
      request:Request
    ):string|Promise<string>;
  }
):Readonly<{
  documents:AuthHttpHandler;
  signup:AuthHttpHandler;
  login:AuthHttpHandler;
  session:AuthHttpHandler;
  logout:AuthHttpHandler;
}>;
