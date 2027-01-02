export type RecoveryStatus='busy'|'unknown'|'unavailable'|'invalid'|'denied'|'proof_required'|'reconciliation_required'|'fenced_no_issue'|'registered'|'recovered'|'dispatched';
export type RecoveryResult=Readonly<{status:RecoveryStatus}>;
export type RecoveryOAuthFields=Readonly<{provider:string;purpose:string;operation:string;navigation:string;locale:string}>;
export function createRecoveryBrowser(options?:{fetcher?:typeof fetch;locks?:LockManager;storage?:Pick<Storage,'getItem'|'setItem'|'removeItem'>;navigateOAuth?:(fields:RecoveryOAuthFields)=>void}):Readonly<{
 recoverUnissued():Promise<RecoveryResult>;recoverPassword(input:{loginIdentifier:string;password:string}):Promise<RecoveryResult>;
 startOAuth(provider:'google'|'yahoo',search:string,locale:'ja'|'en'):Promise<RecoveryResult>;confirmOAuth():Promise<RecoveryResult>;
}>;
