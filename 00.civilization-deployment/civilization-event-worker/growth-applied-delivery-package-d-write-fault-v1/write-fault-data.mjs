// Test-only inputs. No signatures, DB endpoints or credentials.
export const request=Object.freeze({selector:{operation_id:'00000000-0000-4000-8000-000000000001',stage:'fixture'},manifest_sha256:'a'.repeat(64),command_sha256:'b'.repeat(64),expires_at:200});
export const proof=Object.freeze({body:{reserved_at:100},signed_sha256:'c'.repeat(64)});
export const writeInput=Object.freeze({request,proof,raw:'synthetic-test-only'});
export const receipt=Object.freeze({operation_id:request.selector.operation_id,recorded_at:101,commit_confirmed:false});
export const reservation=Object.freeze({state:'committed',selector:request.selector,manifest_sha256:request.manifest_sha256,command_sha256:request.command_sha256,expires_at:request.expires_at,reserved_at:100});
export const ledger=Object.freeze({state:'issued',body:proof.body,proof});
export const dispatch=Object.freeze({state:'claimed',signed_sha256:proof.signed_sha256});
