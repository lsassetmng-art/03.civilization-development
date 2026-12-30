export type AuthOperation='login'|'signup'|'documents'|'session'|'logout';
export type HandoffOperation='continue'|'persona'|'aiworker'|'persona-session'|'aiworker-session';
export function dispatchAuth(operation:AuthOperation,request:Request):Promise<Response>;
export function dispatchHandoff(operation:HandoffOperation,request:Request):Promise<Response>;
export function closeAuthRouteRuntime():Promise<void>;
