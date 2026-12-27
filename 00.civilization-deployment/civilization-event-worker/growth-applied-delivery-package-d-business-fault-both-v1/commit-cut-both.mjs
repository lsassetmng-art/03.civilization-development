// AWS isolated fixture only. Fixed destination identity; no production endpoint.
import assert from 'node:assert/strict';
const targets=Object.freeze({persona:Object.freeze({app:'r37c_c_dedicated_dispatch',user:'r37c_c_test_dispatch',database:'r37c_registry_fixture'}),civilization:Object.freeze({app:'r37c_c_dedicated_relay',user:'r37c_c_test_relay',database:'r37c_a_civ_fixture'})});
const validPort=p=>Number.isInteger(p)&&p>1024&&p<=65535;
export function createDestinationCommitCutClient({Client,proxy,targetPort,side}){
 assert.equal(typeof Client,'function');assert(Object.hasOwn(targets,side));const t=targets[side];
 assert(validPort(targetPort)&&validPort(proxy.port)&&proxy.port!==targetPort);
 let selected=0,attempted=0,evidence=null;
 class FaultClient extends Client{
  constructor(cfg){const target=cfg.application_name===t.app;if(target){assert.equal(++selected,1);assert.equal(cfg.user,t.user);assert.equal(cfg.database,t.database);assert.equal(cfg.host,'127.0.0.1');assert.equal(cfg.port,targetPort);assert.equal(cfg.ssl?.rejectUnauthorized,true)}super(target?{...cfg,port:proxy.port}:cfg);Object.defineProperty(this,'cutTarget',{value:target});}
  async query(...args){if(!this.cutTarget||args[0]!=='COMMIT')return super.query(...args);assert.equal(++attempted,1);proxy.arm('toClient');let settled=false;const ack=Promise.resolve().then(()=>super.query(...args)).then(value=>{settled=true;return {ok:true,value}},error=>{settled=true;return {ok:false,error}});
   try{const blocked=await proxy.waitForBlocked();assert.equal(blocked.direction,'toClient');assert(Number.isSafeInteger(blocked.blockedBytes)&&blocked.blockedBytes>0);assert.equal(settled,false);const cut=proxy.cut();assert.equal(cut.cut,true);const result=await ack;assert.equal(result.ok,false,'R37D_COMMIT_ACK_NOT_LOST');evidence=Object.freeze({side,blockedBytes:blocked.blockedBytes,cut:true});throw result.error;}finally{if(!settled){try{await proxy.close()}finally{await ack}}}
  }
 }
 return Object.freeze({Client:FaultClient,assertCut(){assert.equal(selected,1);assert.equal(attempted,1);assert(evidence?.cut&&evidence.blockedBytes>0,'R37D_BUSINESS_CUT_NOT_PROVEN');return evidence}});
}
