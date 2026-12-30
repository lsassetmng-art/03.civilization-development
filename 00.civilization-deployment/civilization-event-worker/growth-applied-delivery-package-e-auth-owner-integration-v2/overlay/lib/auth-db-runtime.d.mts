import type {createOsHandoffService} from './auth-os-handoff.mjs';
import type { Buffer } from 'node:buffer';
import type {
  PasswordAuthService
} from './auth-password-service.mjs';

export function readAuthRuntimeConfig(
  env?:Record<string,string|undefined>
):{
  hmacKey:Buffer;
  poolOptions:{
    host:string;
    port:number;
    database:string;
    user:string;
    password:string;
    ssl:{
      ca:string;
      rejectUnauthorized:true;
    };
    [key:string]:unknown;
  };
};

export function createAuthRuntime(
  env?:Record<string,string|undefined>
):Promise<Readonly<{
  handoff:ReturnType<typeof createOsHandoffService>;

  service:PasswordAuthService;
  close():Promise<void>;
}>>;
