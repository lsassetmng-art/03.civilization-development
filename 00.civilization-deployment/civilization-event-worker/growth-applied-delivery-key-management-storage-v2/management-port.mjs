// Owner-bound transaction sub-port. No connection/COMMIT or owner credentials exported.
// Caller must hold the independent protected-control-plane fence through COMMIT.
import {isDeepStrictEqual,types} from 'node:util';
import {verifyPinnedManagementApproval} from '../growth-applied-delivery-approval-set-pin-v1/trust-pin.mjs';
const deny=()=>Error('R37C_MANAGEMENT_PORT_DENIED');const need=x=>{if(!x)throw deny()};
const owner="(current_user='persona_r37c_management_owner_v1' AND current_setting('transaction_isolation')='read committed')";
const meta=`, pg_catalog.pg_backend_pid() AS pid, pg_catalog.pg_current_xact_id()::text AS xid, ${owner} AS owner_ok`;
const guard=n=>`${owner} AND pg_catalog.pg_backend_pid()=$${n}::integer AND pg_catalog.pg_current_xact_id()::text=$${n+1}::text`;
const guarded=(expr,n)=>`SELECT CASE WHEN ${guard(n)} THEN ${expr} ELSE NULL END AS value${meta}`;
const lock=`SELECT CASE WHEN ${owner} THEN (SELECT true FROM (SELECT pg_catalog.pg_advisory_xact_lock(12400421002::bigint)) AS l) ELSE false END AS value${meta}`;
const store=guarded('persona_r37c_management.store_verified_v1($1::text,$2::jsonb,$3::bytea,$4::bytea,$5::bytea,$6::text)',7);
const fresh=guarded('persona_r37c_management.assert_ready_v1($1::uuid)',2);
const read=guarded('persona_r37c_management.read_evidence_v1($1::uuid)',2);
const exact=(x,ks)=>{need(x&&typeof x==='object'&&!types.isProxy(x)&&Object.getPrototypeOf(x)===Object.prototype&&Reflect.ownKeys(x).length===ks.length);return Object.fromEntries(ks.map(k=>{const d=Object.getOwnPropertyDescriptor(x,k);need(d?.enumerable&&Object.hasOwn(d,'value'));return [k,d.value]}))};
const pick=v=>Object.fromEntries(['body','canonical_bytes_hex','signature_a_hex','signature_b_hex','manifest_sha256','evidence_sha256'].map(k=>[k,v[k]]));
// readFencedContext must be trusted, independently authenticated and held until outer COMMIT.
// This port verifies returned values, not the physical fence itself; no live wiring until proved.
export function bindManagementStorage(query,readFencedContext,clock=()=>Math.floor(Date.now()/1000)){
 need(typeof query==='function'&&typeof readFencedContext==='function'&&typeof clock==='function');let identity=null,failed=false,busy=false,last=null,ready=false;
 const invoke=async fn=>{if(failed||busy||ready){failed=true;throw deny()}busy=true;try{const v=await fn();need(!failed);return v}catch{failed=true;throw deny()}finally{busy=false}};
 async function call(sql,args=[]){const r=await query(sql,identity?[...args,identity.pid,identity.xid]:args);need(Array.isArray(r?.rows)&&r.rows.length===1);const v=exact(r.rows[0],['value','pid','xid','owner_ok']);need(v.owner_ok===true&&Number.isInteger(v.pid)&&v.pid>0&&typeof v.xid==='string'&&/^[1-9][0-9]*$/.test(v.xid));if(identity)need(v.pid===identity.pid&&v.xid===identity.xid);else identity={pid:v.pid,xid:v.xid};return v.value}
 async function verified(kind,envelope){const c=exact(await readFencedContext(kind),['expected','manifest','policy','pin']);return pick(verifyPinnedManagementApproval(kind,envelope,c.expected,c.manifest,c.policy,c.pin,clock()))}
 return Object.freeze({lockLifecycle:()=>invoke(async()=>{need(!identity);need(await call(lock)===true);return true}),apply: (kind,envelope)=>invoke(async()=>{need(identity&&!last);const v=await verified(kind,envelope);const args=[kind,JSON.stringify(v.body),Buffer.from(v.canonical_bytes_hex,'hex'),Buffer.from(v.signature_a_hex,'hex'),Buffer.from(v.signature_b_hex,'hex'),v.manifest_sha256];need(await call(store,args)===v.evidence_sha256);need(isDeepStrictEqual(await call(read,[v.body.approval_id]),v));last={kind,envelope,v};return v.evidence_sha256}),assertReady:()=>invoke(async()=>{need(identity&&last);need(isDeepStrictEqual(await verified(last.kind,last.envelope),last.v));need(isDeepStrictEqual(await call(fresh,[last.v.body.approval_id]),last.v));ready=true;return true})});
}
