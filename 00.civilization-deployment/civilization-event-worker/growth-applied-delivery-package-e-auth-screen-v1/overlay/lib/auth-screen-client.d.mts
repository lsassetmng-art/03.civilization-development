import type {SessionView,Unavailable,DocumentsView,LoginInput,SignupInput} from './auth-browser-client.mjs';
import type {OwnerMutationResult} from './browser-operation-v2.mjs';
import type {EpochEntryResult} from './epoch-entry-browser.mjs';
export type ScreenSession=SessionView|Unavailable|Readonly<{status:'reconciliation_required'}>;
export type ScreenEntry=EpochEntryResult|Readonly<{status:'unavailable'|'reconciliation_required'}>;
export function createAuthScreenClient(options?:{fetcher?:typeof fetch;locks?:LockManager;storage?:Pick<Storage,'getItem'|'setItem'|'removeItem'>;crypto?:Pick<Crypto,'getRandomValues'>;navigateOAuth?:(fields:Readonly<{provider:string;navigation:string;locale:string}>)=>void}):Readonly<{
 readSession():Promise<ScreenSession>;readDocuments():Promise<DocumentsView|Unavailable>;
 handoffRevision(view:SessionView):string|null;
 prepareFirst():Promise<ScreenEntry>;rotate():Promise<ScreenEntry>;recoverUnused():Promise<ScreenEntry>;
 login(view:SessionView,input:LoginInput):Promise<OwnerMutationResult>;signup(view:DocumentsView,input:SignupInput,acceptedCodes:readonly string[]):Promise<OwnerMutationResult>;logout(view:SessionView):Promise<OwnerMutationResult>;
 startOAuth(provider:'google'|'yahoo',search:string,locale:'ja'|'en'):Promise<Readonly<{status:'invalid'|'dispatched'|'busy'|'unknown'|'unavailable'|'reconciliation_required'}>>;
}>;
