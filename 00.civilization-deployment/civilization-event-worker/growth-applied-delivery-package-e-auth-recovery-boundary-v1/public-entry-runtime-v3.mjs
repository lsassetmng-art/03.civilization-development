// Separate approver process composition. The public dispatcher and cookie owner are not constructed here.
import {createEntryAuthorityV3} from './public-entry-v3.mjs';
import {createPublicEntryAdmissionPgPort} from '../growth-applied-delivery-package-e-auth-public-entry-v1/entry-admission-pg.mjs';
import {createEpochApprovalPgPort} from '../growth-applied-delivery-package-e-auth-epoch-authority-v1/epoch-authority-pg.mjs';
const need=x=>{if(!x)throw Error('AUTH_PUBLIC_ENTRY_RUNTIME_HOLD')};
export function createEntryApproverRuntimeV3({origin,db,Client,proofKey,challengeKey,ownerInspection,clock}){
 need(db&&Object.getPrototypeOf(db)===Object.prototype&&Object.keys(db).length===2&&db.admission&&db.approval&&typeof Client==='function');const a=db.admission,b=db.approval;
 need(a.host===b.host&&a.port===b.port&&a.database===b.database&&Buffer.from(a.ca).equals(Buffer.from(b.ca))&&a.user!==b.user&&a.password!==b.password);
 return createEntryAuthorityV3({origin,proofKey,challengeKey,admissionPort:createPublicEntryAdmissionPgPort(a,Client),approvalPort:createEpochApprovalPgPort(b,Client),ownerInspection,clock});
}
