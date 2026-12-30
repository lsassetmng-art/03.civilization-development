'use strict';
// Immutable source promotion inputs. No deployment, database or credential access.
const fs=require('node:fs'),path=require('node:path'),crypto=require('node:crypto');
const hash=b=>crypto.createHash('sha256').update(b).digest('hex');
const need=(v,m)=>{if(!v)throw Error(m)};
const relok=p=>/^(?:lib\/[a-z0-9.-]+\.(?:mjs|mts)|app\/api\/civilization\/auth\/(?:[a-z-]+\/)+route\.ts)$/.test(p);
const hex=v=>/^[a-f0-9]{64}$/.test(v);
function regular(root,rel,missing=false){
 need(relok(rel),'PATH'); let current=root;
 for(const [i,s] of rel.split('/').entries()){
  current=path.join(current,s);let st;
  try{st=fs.lstatSync(current)}catch(e){if(e.code==='ENOENT'&&missing)return null;throw e}
  need(!st.isSymbolicLink(),'LINK');
  if(i<rel.split('/').length-1){need(st.isDirectory(),'DIRECTORY');continue}
  need(st.isFile()&&st.size<=1024*1024,'FILE');
  const data=fs.readFileSync(current),after=fs.lstatSync(current);
  need(st.ino===after.ino&&st.dev===after.dev&&st.size===after.size&&st.mtimeMs===after.mtimeMs&&st.ctimeMs===after.ctimeMs&&!after.isSymbolicLink(),'CHANGED');return data;
 }
}
function makePlan(root){
 const evidence=path.join(root,'evidence'),source=path.join(evidence,'recovered-web');
 const pins=new Map();
 for(const line of fs.readFileSync(path.join(evidence,'auth-original.sha256'),'utf8').trim().split('\n')){
  const m=/^([a-f0-9]{64}) (.+)$/.exec(line);need(m&&relok(m[2])&&!pins.has(m[2]),'PIN');pins.set(m[2],m[1]);
 }
 need(pins.size===24,'PIN_COUNT');
 const lines=fs.readFileSync(path.join(evidence,'deployed-auth-report.txt'),'utf8').trim().split('\n');
 for(const marker of ['SSM_COMMAND_ID=c4bf5bcb-3228-4ab8-9565-ca5ffcb0922d','SOURCE_TOTAL|0|17|7|24','SSM_FINAL_STATUS=Success','SERVICE_PID_AND_STATE_UNCHANGED=PASS','DB_ACCESS=NONE','SOURCE_CONTENT_EXPORTED=NONE','EXIT_CODE=0','RELEASE_GATE=HOLD'])need(lines.includes(marker),'EVIDENCE');
 const entries=[];const seen=new Set();
 for(const l of lines.filter(l=>l.startsWith('SOURCE|'))){
  const [tag,p,status,old,...extra]=l.split('|');need(!extra.length&&pins.has(p)&&!seen.has(p),'REPORT_PATH');seen.add(p);
  const next=pins.get(p);need(hash(regular(source,p))===next,'SOURCE_HASH');
  need(status==='MISSING'&&old==='-'||status==='DIFFERENT'&&hex(old)&&old!==next,'STATUS');
  entries.push({path:p,action:status==='MISSING'?'add':'replace',expected_deployed_sha256:status==='MISSING'?null:old,recovered_sha256:next});
 }
 need(entries.length===24&&entries.filter(x=>x.action==='add').length===17,'REPORT_COUNT');
 return {schema:'civilization-auth-owner-promotion-plan-v1',baseline:'AWS_STATIC_20261230_222137',deployment_authorized:false,entries:entries.sort((a,b)=>a.path.localeCompare(b.path,'en'))};
}
// Validation of a separately created, quiescent candidate baseline; read-only.
// A hash match is not authority to deploy. No TOCTOU guarantee for a mutable live tree.
function verifyBaseline(plan,root){
 const st=fs.lstatSync(root);need(st.isDirectory()&&!st.isSymbolicLink(),'ROOT');
 for(const row of plan.entries){const data=regular(root,row.path,true);need((data===null?null:hash(data))===row.expected_deployed_sha256,'BASELINE_MISMATCH:'+row.path)}
 return true;
}
module.exports={makePlan,verifyBaseline};
if(require.main===module){const [mode,baseline]=process.argv.slice(2);const plan=makePlan(__dirname);if(mode==='--plan'&&baseline===undefined)console.log(JSON.stringify(plan,null,2));else if(mode==='--verify-baseline'&&baseline){verifyBaseline(plan,baseline);console.log('BASELINE=PASS_READ_ONLY\nRELEASE_GATE=HOLD')}else throw Error('MODE')}
