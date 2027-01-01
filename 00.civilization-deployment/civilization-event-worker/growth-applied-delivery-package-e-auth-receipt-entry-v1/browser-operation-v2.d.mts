import type {Identity,SessionView,DocumentsView,Unavailable,MutationResult,LoginInput,SignupInput} from '../growth-applied-delivery-package-e-auth-owner-integration-v2/overlay/lib/auth-browser-client.mjs';
export type {Identity,SessionView,DocumentsView,LoginInput,SignupInput};
export type OwnerMutationResult=MutationResult|Readonly<{status:'reconciliation_required'|'unavailable'}>;
export const OPERATION_STORAGE_KEY:string;
export const OPERATION_LOCK:string;
export function createOwnerBrowserClientV2(options?:{fetcher?:typeof fetch;locks?:LockManager;storage?:Pick<Storage,'getItem'|'setItem'|'removeItem'>;crypto?:Pick<Crypto,'getRandomValues'>}):Readonly<{
 readSession():Promise<SessionView|Unavailable>;
 readDocuments():Promise<DocumentsView|Unavailable>;
 handoffRevision(view:SessionView):string|null;
 login(view:SessionView,input:LoginInput):Promise<OwnerMutationResult>;
 signup(view:DocumentsView,input:SignupInput,acceptedCodes:readonly string[]):Promise<OwnerMutationResult>;
 logout(view:SessionView):Promise<OwnerMutationResult>;
}>;
