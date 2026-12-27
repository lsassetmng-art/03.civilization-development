'use strict';
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto'),assert=require('node:assert/strict');
const [source,out]=process.argv.slice(2);assert(source&&out);
const sha=x=>crypto.createHash('sha256').update(x).digest('hex');
const one=(s,a,b)=>{assert.equal(s.split(a).length,2,'not unique: '+a.slice(0,100));return s.replace(a,()=>b)};
let s=fs.readFileSync(path.join(source,'live-fixture-fault.mjs'),'utf8');assert.equal(sha(s),'528eb9a1d38e0025156f6c8976ef9c2aaa86d9c665bb0f024bfde12b0c5714f4');
s=one(s,"import {createCommitCutClient} from './commit-cut.mjs';","import {createDestinationCommitCutClient} from './commit-cut-both.mjs';");
s=one(s,'const fault=!recovery&&n===2;','const fault=!recovery&&(n===2||n===4);');
s=one(s,'if(fault){assert.equal(side,"civilization");proxy=await openLoopbackFaultProxy({targetPort:configs.relay.port,deadlineMs:12000});probe=createCommitCutClient({Client:DiagnosticClient,proxy,targetPort:configs.relay.port});run=createDedicatedTransport({configs,Client:probe.Client}).runWrite}', 'if(fault){const expectedSide=n===2?"civilization":"persona";assert.equal(side,expectedSide);const targetPort=configs[side==="civilization"?"relay":"dispatch"].port;proxy=await openLoopbackFaultProxy({targetPort,deadlineMs:12000});probe=createDestinationCommitCutClient({Client:DiagnosticClient,proxy,targetPort,side});run=createDedicatedTransport({configs,Client:probe.Client}).runWrite}');
s=one(s,"if(fault){probe.assertCut();assert.equal(out.status,'UNKNOWN')}","if(fault){assert.equal(probe.assertCut().side,side);assert.equal(out.status,'UNKNOWN')}");
s=one(s,"!recovery&&n===2?'COMMITTED_OBSERVED_HOLD':'COMMITTED_ACK_HOLD'","!recovery&&(n===2||n===4)?'COMMITTED_OBSERVED_HOLD':'COMMITTED_ACK_HOLD'");
// Emit the new marker only after the existing independent committed-row/permit checks.
s=one(s,"else assert.equal(got.row.recorded_at,result.recorded_at);await clean(db);","else assert.equal(got.row.recorded_at,result.recorded_at);await clean(db);if(!recovery&&n===4){assert.equal(pSide,true);assert.equal(result.commit_acknowledged,false);assert.equal(result.retry_allowed,false);assert.equal(sendCount,1);console.log('R37D_BUSINESS_REAL_PERSONA_COMMIT_CUT=PASS')}");
let sh=fs.readFileSync(path.join(source,'run-live-fixture-fault.sh'),'utf8');assert.equal(sha(sh),'4a7ffb07eaf3de071432111fd017ac365cfeed7dd808e6039423fcb8356bb1af');
sh=one(sh,'growth-applied-delivery-package-d-business-coinstall-v1/live-fixture-fault.mjs','growth-applied-delivery-package-d-business-fault-both-v1/live-fixture-fault-both.mjs');
sh=one(sh,'R37D_BUSINESS_REAL_RELAY_COMMIT_CUT=PASS ','R37D_BUSINESS_REAL_RELAY_COMMIT_CUT=PASS R37D_BUSINESS_REAL_PERSONA_COMMIT_CUT=PASS ');
// On failure, retain side-specific markers in the bounded diagnostic output.
sh=one(sh,'R37C_C_[A-Z_]+=PASS|','R37C_C_[A-Z_]+=PASS|R37D_BUSINESS_REAL_[A-Z_]+=PASS|');
fs.mkdirSync(out,{recursive:true});fs.writeFileSync(path.join(out,'live-fixture-fault-both.mjs'),s);fs.writeFileSync(path.join(out,'run-live-fixture-fault-both.sh'),sh);
