// Isolated fixture transport only. Operational service/main.mjs is unchanged.
import assert from 'node:assert/strict';
import {openLoopbackFaultProxy} from './loopback-fault-proxy.mjs';
const specs=Object.freeze({dispatch:{side:'persona',role:'r37c_c_persona_dispatch_v1',database:'r37c_registry_fixture',user:'r37c_c_test_dispatch',schema:'persona_r37c_delivery'},relay:{side:'civilization',role:'r37c_c_civ_relay_v1',database:'r37c_a_civ_fixture',user:'r37c_c_test_relay',schema:'civilization_r37c_delivery'}});
const identSQL="SELECT pg_backend_pid() AS pid,pg_current_xact_id()::text AS xid,(current_user=$1 AND current_setting('transaction_isolation')='read committed') AS ok";
const uid=x=>typeof x==='string'&&/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)&&x!=='00000000-0000-0000-0000-000000000000';
const xid=x=>typeof x==='string'&&/^[1-9][0-9]*$/.test(x)&&BigInt(x)<=18446744073709551615n;
const need=(v,m)=>assert(v,'R37D_FIXTURE_COMMIT_'+m);
export async function openFixtureCommitClient({Client,kind,targetPort,decide,report,deadlineMs=12000}={}){
 need(typeof Client==='function'&&Object.hasOwn(specs,kind)&&typeof decide==='function'&&typeof report==='function','CONFIG');const spec=specs[kind];
 const writeSQL=`SELECT ${spec.schema}.c_transport_write_v1($1::text,$2::jsonb,$3::jsonb,$4::text) AS value`;
 const proxy=await openLoopbackFaultProxy({targetPort,deadlineMs});let chosen=false,closed=false;
 class FixtureClient extends Client{
  #connected=false;#busy=false;#finished=false;#identity=null;#last=null;#operation=null;
  constructor(cfg){need(!chosen&&!closed&&cfg?.host==='127.0.0.1'&&cfg.port===targetPort&&cfg.application_name==='r37c_c_dedicated_'+kind&&cfg.user===spec.user&&cfg.database===spec.database&&cfg.ssl?.rejectUnauthorized===true&&cfg.ssl.ca?.length>0,'CLIENT_SCOPE');super({...cfg,port:proxy.port});chosen=true}
  async connect(...args){need(!this.#connected&&!this.#busy&&!closed&&args.length===0,'CONNECT');this.#busy=true;try{const r=await super.connect();this.#connected=true;return r}finally{this.#busy=false}}
  async query(sql,args){need(this.#connected&&!this.#busy&&!this.#finished&&!closed&&typeof sql==='string'&&Array.isArray(args),'QUERY_SCOPE');this.#busy=true;const last=this.#last;this.#last=null;
   try{
    if(sql==='COMMIT'){
     this.#finished=true;need(args.length===0,'COMMIT_SHAPE');
     if(!this.#operation)return await super.query(sql,args);
     need(last&&this.#identity&&last.pid===this.#identity.pid&&last.xid===this.#identity.xid&&this.processID===last.pid,'FINAL_IDENTITY');
     const meta=Object.freeze({side:spec.side,operation_id:this.#operation,pid:last.pid,xid:last.xid});const direction=await decide(meta);need(direction===null||['toServer','toClient'].includes(direction),'DECISION');
     if(direction===null)return await super.query(sql,args);
     let ack,settled=false;try{proxy.arm(direction);ack=Promise.resolve().then(()=>super.query(sql,args)).then(value=>{settled=true;return{ok:true,value}},error=>{settled=true;return{ok:false,error}});const b=await proxy.waitForBlocked();need(!settled&&b.direction===direction&&Number.isSafeInteger(b.blockedBytes)&&b.blockedBytes>0,'BLOCKED');const cut=proxy.cut();need(cut.cut&&cut.direction===direction&&cut.blockedBytes>=b.blockedBytes,'CUT');const result=await ack;need(!result.ok,'ACK_NOT_LOST');await report(Object.freeze({...meta,direction,blockedBytes:cut.blockedBytes,cut:true}));throw result.error}finally{await proxy.close();if(ack&&!settled)await ack}
    }
    if(sql==='ROLLBACK'){need(args.length===0,'ROLLBACK_SHAPE');this.#finished=true;return await super.query(sql,args)}
    if(sql===writeSQL){need(!this.#operation&&args.length===4&&typeof args[1]==='string'&&this.#identity&&last,'WRITE_SCOPE');const q=JSON.parse(args[1]);need(uid(q?.selector?.operation_id),'WRITE_OPERATION');const r=await super.query(sql,args);need(r?.rows?.length===1&&Object.hasOwn(r.rows[0],'value'),'WRITE_RESULT');this.#operation=q.selector.operation_id;return r}
    const r=await super.query(sql,args);
    if(sql===identSQL){need(args.length===1&&args[0]===spec.role&&r?.rows?.length===1,'IDENTITY_SQL');const v=r.rows[0];need(v.ok===true&&Number.isInteger(v.pid)&&v.pid>0&&v.pid===this.processID&&xid(v.xid),'IDENTITY');if(this.#identity)need(v.pid===this.#identity.pid&&v.xid===this.#identity.xid,'IDENTITY_CHANGE');else this.#identity={pid:v.pid,xid:v.xid};this.#last={pid:v.pid,xid:v.xid}}
    return r;
   }finally{this.#busy=false}
  }
  async end(){try{return await super.end()}finally{closed=true;await proxy.close()}}
 }
 return Object.freeze({Client:FixtureClient,async close(){closed=true;await proxy.close()}});
}
