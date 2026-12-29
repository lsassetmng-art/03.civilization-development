// Read-only observer for disposable PG17 fixtures. Not an admission or stop service.
import assert from 'node:assert/strict';
import {classifyStopFences} from './frozen/growth-applied-delivery-package-c-destination-fence-v1/fence.mjs';
import {setTimeout as delay} from 'node:timers/promises';
const sides=['persona','civilization'];
const uuid=x=>typeof x==='string'&&/^[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const digest=x=>typeof x==='string'&&/^[0-9a-f]{64}$/.test(x);
const xid=x=>typeof x==='string'&&/^[1-9][0-9]{0,19}$/.test(x)&&BigInt(x)<=18446744073709551615n;
const low=x=>String(BigInt(x)%4294967296n);
const dbs={persona:'r37c_registry_fixture',civilization:'r37c_a_civ_fixture'};
const schema=s=>s+'_r37c_delivery';
function identity(t){assert(t&&Number.isSafeInteger(t.pid)&&t.pid>0&&typeof t.started==='string'&&t.started.length>0&&xid(t.xid));return t}
function expected(e){assert(e&&typeof e.deployment==='string'&&/^[A-Za-z0-9._:-]{1,128}$/.test(e.deployment)&&Number.isSafeInteger(e.revision)&&e.revision>=2&&digest(e.manifest_sha256)&&uuid(e.change_ref));return e}
const one=async(c,q,p)=>{const r=await c.query(q,p);assert.equal(r.rows.length,1);return r.rows[0]};
// One statement witnesses the actual waiter->blocker edge AND the matching lock object.
// The lifecycle lock uses the one-bigint advisory namespace (objsubid=1).
export const BLOCK_SQL=`SELECT EXISTS(SELECT 1 FROM pg_stat_activity w JOIN pg_stat_activity b ON b.pid=$3 JOIN pg_locks wl ON wl.pid=w.pid JOIN pg_locks bl ON bl.pid=b.pid WHERE w.pid=$1 AND w.backend_start::text=$2 AND b.backend_start::text=$4 AND w.datname=$5 AND b.datname=$5 AND w.backend_xid::text=$6 AND b.backend_xid::text=$7 AND w.wait_event_type='Lock' AND $3=ANY(pg_blocking_pids(w.pid)) AND NOT wl.granted AND bl.granted AND wl.locktype=bl.locktype AND wl.database IS NOT DISTINCT FROM bl.database AND (( $8='control' AND wl.locktype='advisory' AND wl.classid=2::oid AND wl.objid=3810486410::oid AND wl.objsubid=1 AND wl.classid=bl.classid AND wl.objid=bl.objid AND wl.objsubid=bl.objsubid AND wl.mode='ExclusiveLock' AND bl.mode='ExclusiveLock') OR ($8='destination' AND wl.locktype='relation' AND wl.relation=$9::regclass AND wl.relation=bl.relation AND wl.mode='ShareRowExclusiveLock' AND bl.mode='ShareRowExclusiveLock'))) AS blocked`;
// Only fixed lock types. Caller must have captured each full XID in its actual TX.
export async function waitStopBlocked({client,side,waiter,blocker,kind,timeoutMs=1800}){
 assert(sides.includes(side)&&['control','destination'].includes(kind));assert(kind!=='control'||side==='persona');assert(Number.isSafeInteger(timeoutMs)&&timeoutMs>0&&timeoutMs<=1800);identity(waiter);identity(blocker);assert.notEqual(waiter.pid,blocker.pid);assert.notEqual(waiter.xid,blocker.xid);
 const args=[waiter.pid,waiter.started,blocker.pid,blocker.started,dbs[side],low(waiter.xid),low(blocker.xid),kind,schema(side)+'.operation_receipt_v1'];
 const end=performance.now()+timeoutMs;do{const r=await one(client,BLOCK_SQL,args);assert(typeof r.blocked==='boolean');if(r.blocked)return Object.freeze({side,kind,waiter:Object.freeze({...waiter}),blocker:Object.freeze({...blocker})});if(performance.now()>=end)break;await delay(25)}while(performance.now()<end);throw Error('STOP_BLOCKING_EDGE_NOT_OBSERVED');
}
export const STATUS_SQL='SELECT pg_xact_status($1::xid8) AS status';
export const PIN_SQL=`SELECT deployment,revision::text,manifest_sha256,enabled,change_ref::text,xmin::text AS xmin FROM persona_r37c_control.pin_event WHERE deployment=$1 ORDER BY revision DESC LIMIT 1`;
export const fenceSql=side=>{assert(sides.includes(side));return `SELECT deployment,revision::text,manifest_sha256,enabled,change_ref::text,fence_sha256,writer_xid::text AS xid,proof FROM ${schema(side)}.destination_fence_event_v1 WHERE deployment=$1 ORDER BY revision DESC LIMIT 1`};
function matches(r,e){assert.equal(r.deployment,e.deployment);assert.equal(r.revision,String(e.revision));assert.equal(r.manifest_sha256,e.manifest_sha256);assert.equal(r.enabled,false);assert.equal(r.change_ref,e.change_ref)}
// Independent admin readers, not the writers. Verify physical fixture identity on entry.
// Stop row uses xmin only to link to the independently captured full XID; no numeric XID ordering.
export async function readCommittedStop({routes,pc,cc,expected:want,controlXid,verifiers,now}){
 const e=expected(want);assert(xid(controlXid)&&Number.isSafeInteger(now)&&now>0);assert.equal(await routes.verifyOwners(pc,cc),true);
 const pin=await one(pc,PIN_SQL,[e.deployment]);matches(pin,e);assert.equal(pin.xmin,low(controlXid));assert.equal((await one(pc,STATUS_SQL,[controlXid])).status,'committed');
 const observations=[],fences=[];
 for(const side of sides){const c=side==='persona'?pc:cc,r=await one(c,fenceSql(side),[e.deployment]);matches(r,e);assert(xid(r.xid)&&digest(r.fence_sha256));assert.equal(r.proof?.signed_sha256,r.fence_sha256);assert.equal((await one(c,STATUS_SQL,[r.xid])).status,'committed');observations.push(verifiers[side].observeFence({state:'committed',proof:r.proof},now));fences.push({side,xid:r.xid,fence_sha256:r.fence_sha256});}
 const classification=classifyStopFences(e,...observations);assert.equal(classification.status,'STOP_FENCES_OBSERVED_HOLD');for(const k of ['execution_authorized','retry_allowed','release'])assert.equal(classification[k],false);
 // Test evidence only. Never used to authorize release or retry.
 return Object.freeze({status:'STOP_EVIDENCE_OBSERVED_HOLD',control_xid:controlXid,fences:Object.freeze(fences.map(Object.freeze)),execution_authorized:false,retry_allowed:false,release:false});
}
