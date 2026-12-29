// Isolated fixture only. Never import from the operational worker entrypoint.
// Bind one real PG client to one loopback TCP proxy, and arm only its exact final COMMIT.
import assert from 'node:assert/strict';
import {openLoopbackFaultProxy} from './loopback-fault-proxy.mjs';
const roles=Object.freeze({
 persona:Object.freeze({role:'r37c_c_persona_dispatch_v1',app:'r37c_c_dedicated_dispatch',user:'r37c_c_test_dispatch',db:'r37c_registry_fixture'}),
 civilization:Object.freeze({role:'r37c_c_civ_relay_v1',app:'r37c_c_dedicated_relay',user:'r37c_c_test_relay',db:'r37c_a_civ_fixture'})
});
const identitySQL="SELECT pg_backend_pid() AS pid,pg_current_xact_id()::text AS xid,(current_user=$1 AND current_setting('transaction_isolation')='read committed') AS ok";
const pidOK=x=>Number.isInteger(x)&&x>0;
const xidOK=x=>typeof x==='string'&&/^[1-9][0-9]*$/.test(x)&&BigInt(x)<=18446744073709551615n;
const need=(v,why)=>assert(v,'R37D_ROLE_COMMIT_CUT_'+why);
export async function createRoleCommitCutProbe({Client,side,targetPort,deadlineMs=12000}={}){
 need(typeof Client==='function'&&Object.hasOwn(roles,side),'CONFIG');
 const t=roles[side];
 const proxy=await openLoopbackFaultProxy({targetPort,deadlineMs});
 let chosen,armed,armUsed=false,connecting=false,connected=false,identityFailed=false,finalIdent=false,attempted=false,evidence,ended=false;
 class ProbeClient extends Client{
  constructor(cfg){
   need(!chosen&&!ended&&cfg?.host==='127.0.0.1'&&cfg.port===targetPort&&cfg.application_name===t.app&&cfg.user===t.user&&cfg.database===t.db&&cfg.ssl?.rejectUnauthorized===true&&cfg.ssl.ca?.length>0,'CLIENT_SCOPE');
   super({...cfg,port:proxy.port});chosen=this;
  }
  async connect(...args){need(!connecting&&!connected&&!ended&&args.length===0,'CONNECT_SCOPE');connecting=true;try{const v=await super.connect();connected=true;return v}finally{connecting=false}}
  async query(...args){
   const [sql,params]=args;
   need(connected&&!ended&&!attempted,'NO_REPLAY');
   if(sql==='COMMIT'){
    attempted=true;
    need(armed&&!identityFailed&&finalIdent&&args.length===2&&Array.isArray(params)&&params.length===0&&this.processID===armed.pid,'COMMIT_SCOPE');
    let settled=false,ack;
    try{
     proxy.arm(armed.direction);
     ack=Promise.resolve().then(()=>super.query(...args)).then(value=>{settled=true;return {ok:true,value}},error=>{settled=true;return {ok:false,error}});
     const blocked=await proxy.waitForBlocked();need(blocked.direction===armed.direction&&Number.isSafeInteger(blocked.blockedBytes)&&blocked.blockedBytes>0&&!settled,'BLOCKED_PROOF');
     const cut=proxy.cut();need(cut.cut===true&&cut.direction===armed.direction&&cut.blockedBytes>=blocked.blockedBytes,'CUT_PROOF');
     const result=await ack;need(!result.ok,'ACK_NOT_LOST');
     evidence=Object.freeze({side,pid:armed.pid,xid:armed.xid,direction:armed.direction,blockedBytes:cut.blockedBytes,cut:true});
     throw result.error;
    }finally{await proxy.close();if(ack&&!settled)await ack}
   }
   if(armed){
    // role-db.finish performs this final identity read before sending COMMIT.
    // A failure here must never be mislabeled as a COMMIT cut.
    if(sql==='ROLLBACK'){need(args.length===2&&Array.isArray(params)&&params.length===0,'ROLLBACK_SHAPE');armed=null;finalIdent=false;return super.query(...args)}
    try{need(!identityFailed&&!finalIdent&&sql===identitySQL&&args.length===2&&Array.isArray(params)&&params.length===1&&params[0]===t.role,'FINAL_IDENTITY_SQL');
    const r=await super.query(...args);need(r.rows?.length===1&&r.rows[0].pid===armed.pid&&r.rows[0].xid===armed.xid&&r.rows[0].ok===true,'FINAL_IDENTITY');finalIdent=true;return r;}catch(e){identityFailed=true;throw e}
   }
   return super.query(...args);
  }
  async end(){ended=true;try{return await super.end()}finally{await proxy.close()}}
 }
 return Object.freeze({Client:ProbeClient,
  arm({pid,xid,direction}={}){need(chosen&&connected&&!ended&&!armed&&!armUsed&&!attempted&&pidOK(pid)&&chosen.processID===pid&&xidOK(xid)&&['toServer','toClient'].includes(direction),'ARM_SCOPE');armUsed=true;armed=Object.freeze({pid,xid,direction})},
  assertCut(){need(attempted&&evidence?.cut===true&&evidence.blockedBytes>0,'NO_CUT_PROOF');return evidence},
  async close(){ended=true;await proxy.close()}
 });
}
