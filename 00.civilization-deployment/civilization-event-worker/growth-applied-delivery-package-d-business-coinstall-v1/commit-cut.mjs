// Test-only: do not fabricate a COMMIT status. Cut one actual relay TLS response.
import assert from 'node:assert/strict';
export function createCommitCutClient({Client,proxy,targetPort}){
 assert.equal(typeof Client,'function');assert(Number.isInteger(targetPort)&&targetPort>1024&&targetPort<=65535&&proxy.port!==targetPort);
 let selected=0,attempted=0,evidence=null;
 class FaultClient extends Client{
  constructor(cfg){const target=cfg.application_name==='r37c_c_dedicated_relay';if(target){assert.equal(++selected,1);assert.equal(cfg.user,'r37c_c_test_relay');assert.equal(cfg.database,'r37c_a_civ_fixture');assert.equal(cfg.host,'127.0.0.1');assert.equal(cfg.port,targetPort);assert.equal(cfg.ssl?.rejectUnauthorized,true)}super(target?{...cfg,port:proxy.port}:cfg);this.cutTarget=target}
  async query(...args){if(!this.cutTarget||args[0]!=='COMMIT')return super.query(...args);assert.equal(++attempted,1);proxy.arm('toClient');let settled=false;const ack=Promise.resolve(super.query(...args)).then(value=>{settled=true;return {ok:true,value}},error=>{settled=true;return {ok:false,error}});try{const blocked=await proxy.waitForBlocked();assert.equal(blocked.direction,'toClient');assert(blocked.blockedBytes>0);assert.equal(settled,false);const cut=proxy.cut();assert.equal(cut.cut,true);const result=await ack;assert.equal(result.ok,false,'R37D_COMMIT_ACK_NOT_LOST');evidence=Object.freeze({blockedBytes:blocked.blockedBytes,cut:true});throw result.error}finally{if(!settled){await proxy.close();await ack}}}
 }
 return Object.freeze({Client:FaultClient,assertCut(){assert.equal(selected,1);assert.equal(attempted,1);assert(evidence?.cut&&evidence.blockedBytes>0,'R37D_BUSINESS_CUT_NOT_PROVEN');return evidence}})
}
