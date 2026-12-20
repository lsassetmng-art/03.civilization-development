// Test-only exact derivation of the two successful isolated runners. No production inputs.
const fs=require('node:fs'),p=require('node:path'),a=require('node:assert/strict'),c=require('node:crypto'),z=require('node:zlib'),{spawnSync}=require('node:child_process');
const [positive,owner,deps,payload,out]=process.argv.slice(2),sha=b=>c.createHash('sha256').update(b).digest('hex');
const once=(s,x,y)=>{a.equal(s.split(x).length,2,'anchor '+x.slice(0,100));return s.replace(x,()=>y)};
const all=(s,x,y,n)=>{a.equal(s.split(x).length,n+1,'count '+x.slice(0,100));return s.split(x).join(y)};
let s=fs.readFileSync(positive,'utf8'),o=fs.readFileSync(owner,'utf8');a.equal(sha(s),'6d077a58050475f0493b80fa0226f912b2c05b2b7e3ed5f10091adfb34cfb86f');a.equal(sha(o),'228e0badea32272b92fd52a775c99994ebd59101bbf8f2f92ca860a556d9804a');
function segment(t,open,close){a.equal(t.split(open).length,2);const i=t.indexOf(open)+open.length,j=t.indexOf(close,i);a(j>i);return {i,j,body:t.slice(i,j)+'\n'};}
function replaceSegment(t,v,b){a(b.endsWith('\n'));return t.slice(0,v.i)+b.slice(0,-1)+t.slice(v.j);}
const op=segment(o,"emit_remote(){ cat <<'R37A_REMOTE_EOF'\n",'\nR37A_REMOTE_EOF\n}');let child=op.body;
// Child inherits the parent's exact lock, rather than opening a second file description.
child=once(child,'exec 9>/run/lock/r124-d4-r23.lock\nflock -n 9 || stop REMOTE_R23_LOCKED','[[ $(stat -Lc \'%d:%i\' /proc/self/fd/9) == $(stat -c \'%d:%i\' /run/lock/r124-d4-r23.lock) ]] || stop R37X_LOCK_IDENTITY\nflock -n 9 || stop R37X_LOCK_MISSING');
const oldObs=fs.readFileSync(p.join(deps,'growth-applied-delivery-real-seal-owner-bridge-v2','observe-fixture.mjs'),'utf8');a.equal(sha(oldObs),'57925018808b010851bf412a55765cf5272e5b9001a59075675ae8c0dbf7c608');
const obs=oldObs+`\nif(mode==='restart'){const b={source:Buffer.from(source.source).toString('base64'),original:Buffer.from(source.original).toString('base64'),seal:Buffer.from(source.seal).toString('base64'),receiver:Buffer.from(r.raw).toString('base64'),receiverSha256:r.digest,evidence:result.evidence};writeFileSync(dir+'/r37x-owner-input.json',JSON.stringify(b),{flag:'wx',mode:0o600});}\n`;
child=once(child,Buffer.from(oldObs).toString('base64'),Buffer.from(obs).toString('base64'));child=once(child,sha(oldObs),sha(obs));
child=once(child,'stop_db\nphase=complete; success=1',`stop_db
phase=handoff
handoff=\${1:-}
[[ $handoff =~ ^/tmp/r124-r26ssm\\.[A-Za-z0-9]{8}/r37x-owner-input\\.json$ && -d \${handoff%/*} && ! -L \${handoff%/*} && $(realpath -e "\${handoff%/*}") == "\${handoff%/*}" && $(stat -c '%u:%a' "\${handoff%/*}") == 0:700 && ! -e $handoff && ! -L $handoff ]] || stop R37X_HANDOFF_PATH
f="$clone/r37x-owner-input.json"
[[ -f $f && ! -L $f && $(realpath -e "$f") == "$f" && $(stat -c '%u:%a' "$f") == "$uid:600" && $(stat -c %s "$f") -le 600000 ]] || stop R37X_HANDOFF_FILE
(set -o noclobber; asuser cat "$f" > "$handoff") || stop R37X_HANDOFF_COPY
[[ $(stat -c '%u:%a' "$handoff") == 0:600 ]] || stop R37X_HANDOFF_MODE
echo R37X_OWNER_HANDOFF=PASS
phase=complete; success=1`);
const rp=segment(s,"emit_remote(){ cat <<'R23_EXACT_REMOTE'\n",'\nR23_EXACT_REMOTE\n}');let remote=rp.body;
const marks=['R37X_OWNER_HANDOFF=PASS','R37X_SEAL_REOBSERVATION=PASS','R37X_REAL_OWNER_WRITE=PASS'];
// Only the child envelope is decoded locally on the EC2 host. Its evidence is never printed.
const childVerifier=`const fs=require('fs'),z=require('zlib'),c=require('crypto'),a=require('assert/strict');try{const m=/^R23_LOG_SHA256=([a-f0-9]{64})\\nR23_LOG_GZIP_B64=([A-Za-z0-9+/=]{1,22000})\\nR23_REMOTE_EXIT=([0-9]{1,3})\\nR23_WRAPPER_END=YES\\n?$/.exec(fs.readFileSync(process.argv[2],'utf8'));a(m);const b=Buffer.from(m[2],'base64');a.equal(b.toString('base64'),m[2]);const raw=z.gunzipSync(b,{maxOutputLength:512*1024});a.equal(c.createHash('sha256').update(raw).digest('hex'),m[1]);const l=raw.toString('utf8').split('\\n');for(const line of l)if(/^(?:R37A_PHASE|R37A_CLONE_CLEANUP|R33_FROZEN_UNCHANGED|R33_VERIFY_FAILED|R37O_SOURCE_ERROR_LOCATION|R37O_FIXTURE_FAILED|R37O_FIXTURE_ERROR_LOCATION|HOLD_REASON|ERROR_LINE)=[A-Za-z0-9_:.-]{1,100}$/.test(line))console.log('R37X_CHILD_'+line);a.equal(m[3],'0');for(const k of ['R37A_SIX_SEALS=PASS','R37O_ORIGINAL_CANONICAL_BYTES=PASS','R37O_OWNER_BYTES=PASS','R37O_PAIR_VERIFY=PASS','R37O_NEGATIVE_CONTRACT=PASS','R37O_RESTART_EVIDENCE=PASS','R37A_TRANSPORT_UNRESOLVED_DENIED=PASS','R37A_RESTART_EXACT_EVIDENCE=PASS','R37A_CLONE_CLEANUP=PASS','R33_FROZEN_UNCHANGED=PASS','HOST_RPM_BASELINE=PASS','DEV_SERVICES_UNCHANGED=PASS','R37A_RUNTIMES_UNCHANGED=PASS','R37X_OWNER_HANDOFF=PASS','FINAL_RESULT=PASS_R37B_ISOLATED_REAL_SEAL_OWNER_PAIR'])a(l.includes(k));console.log('R37X_OWNER_HANDOFF=PASS');console.log('R37X_SEAL_REOBSERVATION=PASS');}catch{console.error('R37X_OWNER_ENVELOPE_INVALID');process.exitCode=2;}`;
// Exercise the actual child envelope verifier, including a missing marker and a nonzero exit.
const tmp=fs.mkdtempSync(p.join(require('node:os').tmpdir(),'r37x-envelope-'));
try{const f=p.join(tmp,'envelope'),required=['R37A_SIX_SEALS=PASS','R37O_ORIGINAL_CANONICAL_BYTES=PASS','R37O_OWNER_BYTES=PASS','R37O_PAIR_VERIFY=PASS','R37O_NEGATIVE_CONTRACT=PASS','R37O_RESTART_EVIDENCE=PASS','R37A_TRANSPORT_UNRESOLVED_DENIED=PASS','R37A_RESTART_EXACT_EVIDENCE=PASS','R37A_CLONE_CLEANUP=PASS','R33_FROZEN_UNCHANGED=PASS','HOST_RPM_BASELINE=PASS','DEV_SERVICES_UNCHANGED=PASS','R37A_RUNTIMES_UNCHANGED=PASS','R37X_OWNER_HANDOFF=PASS','FINAL_RESULT=PASS_R37B_ISOLATED_REAL_SEAL_OWNER_PAIR'];
 function envelope(lines,rc=0){const raw=Buffer.from(lines.join('\n')+'\n');return 'R23_LOG_SHA256='+sha(raw)+'\nR23_LOG_GZIP_B64='+z.gzipSync(raw).toString('base64')+'\nR23_REMOTE_EXIT='+rc+'\nR23_WRAPPER_END=YES\n';}
 for(const [value,expected] of [[envelope(required),0],[envelope(required.slice(1)),2],[envelope(required,2),2],[envelope(required).replace(/SHA256=./,'SHA256=x'),2]]){fs.writeFileSync(f,value);const r=spawnSync(process.execPath,['-',f],{input:childVerifier,encoding:'utf8'});a.equal(r.status,expected,r.stdout+r.stderr);}
 console.log('R37X_CHILD_ENVELOPE_SELFTEST=PASS_4');
}finally{fs.rmSync(tmp,{recursive:true,force:true});}
const childB64=Buffer.from(child).toString('base64');
const inject=`
# Run verified owner clone before creating the governance stage, under the same lock.
printf '%s' '${childB64}' | base64 -d > "$work/r37x-owner.sh"
printf '%s  %s\\n' '${sha(child)}' "$work/r37x-owner.sh" | sha256sum --quiet -c -
bash -n "$work/r37x-owner.sh"
r37x_child_rc=0
bash "$work/r37x-owner.sh" "$work/r37x-owner-input.json" > "$work/r37x-child-envelope" 2> "$work/r37x-child-stderr" || r37x_child_rc=$?
node - "$work/r37x-child-envelope" <<'R37X_CHILD_VERIFY'
${childVerifier}
R37X_CHILD_VERIFY
((r37x_child_rc==0)) || stop R37X_OWNER_CHILD_REVIEW
[[ -f "$work/r37x-owner-input.json" && ! -L "$work/r37x-owner-input.json" && $(stat -c '%u:%a' "$work/r37x-owner-input.json") == 0:600 ]] || stop R37X_OWNER_INPUT_MISSING
r37x_digest=$(sha256sum "$work/r37x-owner-input.json" | awk '{print $1}')
[[ $r37x_digest =~ ^[a-f0-9]{64}$ ]] || stop R37X_OWNER_DIGEST
`;
remote=once(remote,'flock -n 9 || stop REMOTE_R23_LOCKED\n','flock -n 9 || stop REMOTE_R23_LOCKED\n'+inject);
remote=once(remote,'cp -a "$stage/input" "$td/input"','install -m 400 -o "$uid" -g "$gid" "$work/r37x-owner-input.json" "$td/r37x-owner-input.json"\nprintf \'%s  %s\\n\' "$r37x_digest" "$td/r37x-owner-input.json" | sha256sum --quiet -c -\nrm -- "$work/r37x-owner-input.json"\ncp -a "$stage/input" "$td/input"');
remote=once(remote,'LC_ALL=C bash "$td/input/$id.sh"','LC_ALL=C R37X_OWNER_SHA256="$r37x_digest" bash "$td/input/$id.sh"');
remote=once(remote,'R37W_ORIGINAL_FIXTURE_RESTORED=PASS\n(cd "$td/03.civilization-development";','R37W_ORIGINAL_FIXTURE_RESTORED=PASS R37X_REAL_OWNER_WRITE=PASS\n(cd "$td/03.civilization-development";');
remote=once(remote,'echo R29_FROZEN_DB_ACCESS=NONE','echo R29_FROZEN_DB_ACCESS=NONE\necho R37X_R33_ACCESS=VERIFIED_CLONE_ONLY');
s=replaceSegment(s,rp,remote);
const ip=segment(s,"emit_R11B(){ cat <<'R29_RUNNER_0'\n",'\nR29_RUNNER_0\n}');let inner=ip.body;
const old=fs.readFileSync(p.join(deps,'growth-applied-delivery-sealed-write-pg17-v1','positive-write.mjs'),'utf8');a.equal(sha(old),'28e5cac6a747c7068b300a5c49377077224563fef3b9b4384f5365d95b2751a5');
let pos=once(old,"import {syntheticOwnerInput} from './synthetic-owner-input.mjs';","import {syntheticOwnerInput} from './synthetic-owner-input.mjs';\nimport {readOwnerInput} from './owner-input.mjs';\nimport {unlinkSync} from 'node:fs';");
pos=once(pos,'const args=()=>({input:syntheticOwnerInput(),','const args=(input=syntheticOwnerInput())=>({input,');
pos=once(pos,'const r=await runIsolatedSealedWriteFixture(args());','const real=readOwnerInput(process.env.HOME,process.env.R37X_OWNER_SHA256);unlinkSync(process.env.HOME+"/r37x-owner-input.json");\n const r=await runIsolatedSealedWriteFixture(args(real.input));assert.deepEqual(r.evidence,real.evidence);');
pos=once(pos,"console.log('R37W_POSITIVE_TLS_PASS=4');","console.log('R37W_POSITIVE_TLS_PASS=4');console.log('R37X_REAL_OWNER_WRITE=PASS');");
inner=once(inner,old,pos);inner=once(inner,sha(old),sha(pos));
const adapter=fs.readFileSync(p.join(payload,'owner-input.mjs'),'utf8');a(adapter.endsWith('\n'));
const anchor=`printf '%s  %s\\n' '${sha(pos)}' "$stage/r37w/positive-write.mjs" | sha256sum --quiet -c -\n`;
inner=once(inner,anchor,anchor+`cat > "$stage/r37w/owner-input.mjs" <<'R37X_ADAPTER_EOF'\n${adapter}R37X_ADAPTER_EOF\nprintf '%s  %s\\n' '${sha(adapter)}' "$stage/r37w/owner-input.mjs" | sha256sum --quiet -c -\n`);
// Patch the exact clone body AND its enclosing materialization pin as one operation.
const cloneFile='r37w/run-positive-clone.sh';
const clone=fs.readFileSync(p.join(deps,'growth-applied-delivery-sealed-write-pg17-v1','run-positive-clone.sh'),'utf8');
a.equal(sha(clone),'65754477545e1d63d52e786a8939f6735a2867b8a791b4a9cff72a7b10c9a281');
const cloneNew=once(clone,'grep -Fxq R37W_POSITIVE_TLS_PASS=4 "$work/r37w-results.txt"','grep -Fxq R37W_POSITIVE_TLS_PASS=4 "$work/r37w-results.txt"\n grep -Fxq R37X_REAL_OWNER_WRITE=PASS "$work/r37w-results.txt"');
const emitClone=b=>`cat > "$stage/${cloneFile}" <<'R37W_POSITIVE_PAYLOAD'\n${b}R37W_POSITIVE_PAYLOAD\nprintf '%s  %s\\n' '${sha(b)}' "$stage/${cloneFile}" | sha256sum --quiet -c -\n`;
inner=once(inner,emitClone(clone),emitClone(cloneNew));
console.log('R37X_CLONE_BODY_OLD_SHA256='+sha(clone));console.log('R37X_CLONE_BODY_NEW_SHA256='+sha(cloneNew));
// Execute all emitted positive-stage heredocs and their actual checksum commands, not just bash -n.
const blockRe=/^cat > "\$stage\/(r37w(?:-verify-positive\.mjs|\/[A-Za-z0-9_.\/-]+)|r31\/appointment-positive-r37w\.mjs)" <<'(R37W_POSITIVE_PAYLOAD|R37X_ADAPTER_EOF)'\n([\s\S]*?)^\2\n(printf '%s  %s\\n' '[0-9a-f]{64}' "\$stage\/\1" \| sha256sum --quiet -c -)\n/gm;
const blocks=[...inner.matchAll(blockRe)];a.equal(blocks.length,18,'positive stage block count');a.equal(new Set(blocks.map(x=>x[1])).size,blocks.length);
const stageTest=fs.mkdtempSync(p.join(require('node:os').tmpdir(),'r37x-stage-'));
try{
 for(const b of blocks)fs.mkdirSync(p.dirname(p.join(stageTest,b[1])),{recursive:true});
 const run=txt=>spawnSync('bash',['-e','-u','-o','pipefail'],{input:txt,env:{...process.env,stage:stageTest},encoding:'utf8'});
 const actual=blocks.map(x=>x[0]).join('');const result=run(actual);a.equal(result.status,0,'stage materialization: '+result.stderr);for(const b of blocks)a(fs.readFileSync(p.join(stageTest,b[1])).equals(Buffer.from(b[3])));
 const cb=blocks.find(x=>x[1]===cloneFile);a(cb);a.equal(run(cb[0].replace(sha(cloneNew),sha(clone))).status,1,'stale clone pin must fail');
 a.equal(run(cb[0].replace('# Sourced only','# Modified')).status,1,'changed clone body must fail');
 console.log('R37X_STAGE_MATERIALIZATION=PASS_'+blocks.length);console.log('R37X_STAGE_NEGATIVE=PASS_2');
}finally{fs.rmSync(stageTest,{recursive:true,force:true});}
s=replaceSegment(s,ip,inner);s=all(s,sha(ip.body),sha(inner),3);
s=once(s,'"R37W_ORIGINAL_FIXTURE_RESTORED=PASS","R29_ORIGINAL_INPUTS_UNCHANGED=PASS"','"R37W_ORIGINAL_FIXTURE_RESTORED=PASS",'+marks.map(x=>JSON.stringify(x)).join(',')+',"R29_ORIGINAL_INPUTS_UNCHANGED=PASS"');
s=once(s,'R37W_ORIGINAL_FIXTURE_RESTORED=PASS\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS','R37W_ORIGINAL_FIXTURE_RESTORED=PASS\\n'+marks.join('\\n')+'\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS');
s=all(s,'PASS_R37W_PG17_SYNTHETIC_AUTHORIZED_WRITE_AND_REGRESSION','PASS_R37X_PG17_REAL_SEAL_FIXTURE_WRITE_AND_REGRESSION',3);
s=once(s,'FINAL_RESULT=HOLD_R37W_POSITIVE','FINAL_RESULT=HOLD_R37X_REAL_SEAL_WRITE');
s=once(s,'PG_TEST_SCOPE=PG17_17_11_ISOLATED_R37W_SYNTHETIC_OWNER_HTTPS_AUTH_FIXTURE','PG_TEST_SCOPE=PG17_17_11_ISOLATED_REAL_SEAL_OWNER_HTTPS_AUTH_FIXTURE');
s=all(s,'R22_R124_D4_R37W_POSITIVE_XXXXXXXX.txt','R22_R124_D4_R37X_REAL_SEAL_WRITE_XXXXXXXX.txt',2);s=all(s,'echo R124_D4_R37W_POSITIVE_PG17','echo R124_D4_R37X_REAL_SEAL_WRITE_PG17',2);
s=once(s,'active="$state/r37w-positive-active"','active="$state/r37x-real-seal-write-active"');s=all(s,'R37W_POSITIVE_ACTIVE','R37X_REAL_SEAL_WRITE_ACTIVE',2);s=once(s,'"$state/r37w-positive-completed-$cid"','"$state/r37x-real-seal-write-completed-$cid"');
s=once(s,'assert.equal(decode(x,id).pass,true);', 'assert.equal(decode(x,id).pass,true);for(const k of '+JSON.stringify(marks)+'){const missing=Buffer.from(raw.toString().split("\\n").filter(v=>v!==k).join("\\n"));const y={...x,StandardOutputContent:"R23_LOG_SHA256="+hash(missing)+"\\nR23_LOG_GZIP_B64="+zlib.gzipSync(missing).toString("base64")+"\\nR23_REMOTE_EXIT=0\\nR23_WRAPPER_END=YES\\n"};assert.equal(decode(y,id).pass,false);}console.log("R37X_SSM_REQUIRED_MARKERS=PASS_3");');
s=once(s,'R37W_ORIGINAL_FIXTURE_RESTORED|R29_R11B_ASSERTIONS','R37W_ORIGINAL_FIXTURE_RESTORED|R37X_[A-Z_]+|R29_R11B_ASSERTIONS');
// Check shell syntax of embedded children and both derived scripts without invoking AWS.
for(const [name,text] of [['owner-child',child],['outer-remote',remote],['positive-inner',inner],['outer-runner',s]]){const x=spawnSync('bash',['-n'],{input:text,encoding:'utf8'});a.equal(x.status,0,name+':'+x.stderr);}
for(const [name,text] of [['owner-observer',obs],['positive-write',pos],['owner-input',adapter]]){const x=spawnSync(process.execPath,['--input-type=module','--check'],{input:text,encoding:'utf8'});a.equal(x.status,0,name+':'+x.stderr);}
fs.writeFileSync(out,s,{flag:'wx',mode:0o700});console.log('R37X_DERIVED_RUNNER_SHA256='+sha(s));
