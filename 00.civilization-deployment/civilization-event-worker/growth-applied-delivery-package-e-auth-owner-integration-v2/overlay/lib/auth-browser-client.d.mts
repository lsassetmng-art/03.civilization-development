export type Identity = Readonly<{civilizationId:string;displayName:string;loginMethod:string;expiresAt:string}>;
export type SessionView = Readonly<{status:'anonymous'}> | Readonly<{status:'authenticated';identity:Identity}>;
export type LegalDocument = Readonly<{code:string;version:string;contentSha256:string;content:string}>;
export type DocumentsView = Readonly<{status:'documents';documents:readonly LegalDocument[]}>;
export type Unavailable = Readonly<{status:'unavailable'|'busy'}>;
export type MutationResult = Readonly<{status:'accepted'|'unknown'|'invalid'|'busy'}> | Readonly<{status:'rejected';code:string}>;
export type LoginInput = {loginIdentifier:string;password:string};
export type SignupInput = LoginInput & {displayName:string;passwordConfirmation:string};
export function createAuthBrowserClient(fetcher?: typeof fetch): Readonly<{
  readSession():Promise<SessionView|Unavailable>;
  login(view:SessionView,input:LoginInput):Promise<MutationResult>;
  handoffRevision(view:SessionView):string|null;
  logout(view:SessionView):Promise<MutationResult>;
  readDocuments():Promise<DocumentsView|Unavailable>;
  signup(view:DocumentsView,input:SignupInput,acceptedCodes:readonly string[]):Promise<MutationResult>;
}>;
