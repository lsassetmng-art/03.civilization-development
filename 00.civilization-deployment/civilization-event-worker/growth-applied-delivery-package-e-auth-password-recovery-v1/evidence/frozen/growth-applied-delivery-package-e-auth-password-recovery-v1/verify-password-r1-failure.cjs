'use strict';
const a=require('node:assert/strict'),fs=require('node:fs');
const id='16baa5e0-4dfb-4b4f-95c3-4b0adce74d75';
const manifest='d35d7ee39f44e0d83b7329a682d7553615e2450986e4962092791697512077a2';
const baseline=['aiworker-os-web.service|244882','civilization-os-web.service|162321','civilization-portal.service|162290'];
const markers=['REMOTE_EXECUTED_MANIFEST_SHA256='+manifest,'PASSWORD_RECOVERY_INSTALL_ROLLBACK=PASS','PASSWORD_RECOVERY_ACL_TLS=PASS','PASSWORD_RECOVERY_SIGNUP_RECEIPT=PASS','PASSWORD_RECOVERY_TEST_FAILURE_STAGE=TARGET|CLASS=ASSERTION|LOC=24:89,32:175|TRACE=FALSE,P0001','ISOLATED_CLUSTER_STOP=PASS','HOLD=REMOTE_TEST_FAILED_2','R23_DEV_SERVICES_RESTORED=PASS','PRIVATE_RUNTIME_UNCHANGED=PASS','REMOTE_CLEANUP=PASS'];
function verify(r,target){a.equal(r.CommandId,id);a.equal(r.InstanceId,target);a.equal(r.DocumentName,'AWS-RunShellScript');a.equal(r.Status,'Failed');a.equal(r.ResponseCode,2);const lines=new Set((r.StandardOutputContent||'').split(/\r?\n/));for(const m of markers)a.ok(lines.has(m),'missing marker');for(const b of baseline){const [u,p]=b.split('|');for(const stage of ['before','final'])a.ok(lines.has(`DEV_SERVICE_STATE|${u}|${stage}|active|running|main=${p}|control=0|result=success`),'service state');}a.ok(!lines.has('PG17_PASSWORD_RECOVERY=PASS_ISOLATED'));a.ok(!lines.has('PASSWORD_RECOVERY_EXACT_AND_MULTI_DEVICE=PASS'));return true;}
module.exports={verify,id};
if(require.main===module){try{verify(JSON.parse(fs.readFileSync(process.argv[2],'utf8')),process.argv[3]);console.log('R1_FAILED_TERMINAL_AND_CLEANUP=PASS')}catch{process.exitCode=2}}
