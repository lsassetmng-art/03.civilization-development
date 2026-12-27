import {test} from 'node:test';
import assert from 'node:assert/strict';
import {createDestinationCommitCutClient} from './commit-cut-both.mjs';
const cfg={persona:{host:'127.0.0.1',port:15432,database:'r37c_registry_fixture',user:'r37c_c_test_dispatch',ssl:{rejectUnauthorized:true},application_name:'r37c_c_dedicated_dispatch'},civilization:{host:'127.0.0.1',port:15434,database:'r37c_a_civ_fixture',user:'r37c_c_test_relay',ssl:{rejectUnauthorized:true},application_name:'r37c_c_dedicated_relay'}};
function fixture(side,{early=false,wrong=false,bytes=16,cutOk=true,blockedError=false,successOnCut=false}={}){
 let reject,resolve,arm=0,cut=0,closed=0,commits=0;
 class Base{constructor(c){this.cfg=c}async query(s){if(s!=='COMMIT'||this.cfg.port!==15433)return s;commits++;if(early)return 'COMMIT';return new Promise((a,b)=>{resolve=a;reject=b})}}
 const proxy={port:15433,arm(d){assert.equal(d,'toClient');arm++},async waitForBlocked(){await new Promise(r=>setImmediate(r));if(blockedError)throw Error('blocked deadline');return {direction:wrong?'toServer':'toClient',blockedBytes:bytes}},cut(){cut++;if(successOnCut)resolve('COMMIT');else reject(Error('network closed'));return {cut:cutOk}},async close(){closed++;reject?.(Error('closed'))}};
 const x=createDestinationCommitCutClient({Client:Base,proxy,targetPort:cfg[side].port,side});return {x,proxy,Base,counts:()=>({arm,cut,closed,commits})};
}
for(const side of Object.keys(cfg)){
 test(side+' exact write route only; ACK lost, not fabricated',async()=>{const f=fixture(side),opposite=side==='persona'?'civilization':'persona',p=new f.x.Client(cfg[opposite]),c=new f.x.Client(cfg[side]);assert.equal(p.cfg.port,cfg[opposite].port);assert.equal(c.cfg.port,15433);assert.equal(await p.query('COMMIT'),'COMMIT');assert.equal(await c.query('BEGIN'),'BEGIN');await assert.rejects(c.query('COMMIT'),/network closed/);assert.deepEqual(f.x.assertCut(),{side,blockedBytes:16,cut:true});assert.deepEqual(f.counts(),{arm:1,cut:1,closed:0,commits:1});await assert.rejects(c.query('COMMIT'));assert.equal(f.counts().commits,1)});
 for(const [key,value] of Object.entries({database:'wrong',user:'wrong',host:'example.invalid',port:15435,ssl:{rejectUnauthorized:false}}))test(side+' rejects wrong '+key,()=>{const f=fixture(side);assert.throws(()=>new f.x.Client({...cfg[side],[key]:value}));assert.throws(f.x.assertCut)});
 test(side+' duplicate target connection denied',()=>{const f=fixture(side);new f.x.Client(cfg[side]);assert.throws(()=>new f.x.Client(cfg[side]));assert.throws(f.x.assertCut)});
 test(side+' actual ACK before cut rejected',async()=>{const f=fixture(side,{early:true}),c=new f.x.Client(cfg[side]);await assert.rejects(c.query('COMMIT'));assert.throws(f.x.assertCut);assert.equal(f.counts().cut,0)});
}
for(const [name,opts] of [['wrong direction',{wrong:true}],['no blocked bytes',{bytes:0}],['invalid cut',{cutOk:false}],['deadline',{blockedError:true}],['COMMIT actually acknowledged',{successOnCut:true}]])test(name+' cannot pass',async()=>{const f=fixture('persona',opts),c=new f.x.Client(cfg.persona);await assert.rejects(c.query('COMMIT'));assert.throws(f.x.assertCut);assert.equal(f.counts().commits,1);if(opts.wrong||opts.bytes===0||opts.blockedError)assert.equal(f.counts().closed,1)});
test('unknown side and same proxy endpoint denied',()=>{class Base{};assert.throws(()=>createDestinationCommitCutClient({Client:Base,proxy:{port:15433},targetPort:15432,side:'other'}));assert.throws(()=>createDestinationCommitCutClient({Client:Base,proxy:{port:15432},targetPort:15432,side:'persona'}))});
