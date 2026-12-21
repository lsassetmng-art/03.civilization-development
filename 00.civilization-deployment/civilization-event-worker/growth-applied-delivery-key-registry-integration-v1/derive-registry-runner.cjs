// Derive only an isolated R36 rehearsal; the old runner and its tests stay intact.
const fs=require('node:fs'),p=require('node:path'),a=require('node:assert/strict'),c=require('node:crypto'),cp=require('node:child_process');
const [source,deps,payload,out,checkdir]=process.argv.slice(2),sha=x=>c.createHash('sha256').update(x).digest('hex');
let s=fs.readFileSync(source,'utf8');a.equal(sha(s),'f0246befea1e2aaabd13cc677c09a095ed3a7ab9eeb2627f7fee1f5fae1e56a9');
function once(x,from,to){a.equal(x.split(from).length,2,from);return x.replace(from,()=>to)}
function all(x,from,to,n){a.equal(x.split(from).length,n+1,from);return x.split(from).join(to)}
// This manifest is generated from the exact existing source and integration payload at packaging time.
const manifest=JSON.parse(fs.readFileSync(p.join(deps,'stage-manifest.json'),'utf8'));
let insert='mkdir -m 700 "$stage/r37c"\n';const dirs=new Set();for(const [rel,h] of Object.entries(manifest)){
 a(/^(?:[A-Za-z0-9_.-]+\/)?[A-Za-z0-9_.-]+$/.test(rel)&&!rel.split('/').includes('..'));const from=rel.includes('/')?p.join(deps,rel):p.join(payload,rel),b=fs.readFileSync(from,'utf8');a.equal(sha(b),h,rel);a(b.endsWith('\n')&&!b.split('\n').includes('R37C_STAGE_PAYLOAD'));
 const d=p.dirname(rel);if(d!=='.'&&!dirs.has(d)){dirs.add(d);insert+=`mkdir -m 700 "$stage/r37c/${d}"\n`;}insert+=`cat > "$stage/r37c/${rel}" <<'R37C_STAGE_PAYLOAD'\n${b}R37C_STAGE_PAYLOAD\nprintf '%s  %s\\n' '${h}' "$stage/r37c/${rel}" | sha256sum --quiet -c -\n`;
}
// Execute the exact generated materialization block before AWS transfer, not only a syntax check.
fs.mkdirSync(checkdir,{mode:0o700});const t=cp.spawnSync('bash',['-euc',insert],{env:{...process.env,stage:checkdir},encoding:'utf8'});a.equal(t.status,0,t.stderr);for(const [rel,h] of Object.entries(manifest))a.equal(sha(fs.readFileSync(p.join(checkdir,'r37c',rel))),h,rel);console.log('R37C_REGISTRY_STAGE_MATERIALIZATION=PASS_'+Object.keys(manifest).length);
// One corrupted file is rejected by the same digest check used by the generated remote block.
const rel=Object.keys(manifest)[0],bad=p.join(checkdir,'r37c',rel);fs.appendFileSync(bad,'\nCORRUPTED\n');const neg=cp.spawnSync('sha256sum',['--quiet','-c','-'],{input:`${manifest[rel]}  ${bad}\n`,encoding:'utf8'});a.equal(neg.status,1);console.log('R37C_REGISTRY_STAGE_TAMPER_DENIED=PASS');
const fixtureFile=p.join(checkdir,'fixture.sql');const fixtureResult=cp.spawnSync(process.execPath,[p.join(checkdir,'r37c/growth-applied-delivery-key-registry-storage-v1/registry-storage.fixture.mjs'),'--emit-fixture',fixtureFile],{encoding:'utf8'});a.equal(fixtureResult.status,0,fixtureResult.stderr);const runSource=fs.readFileSync(p.join(checkdir,'r37c/run-registry-fixture.sh'),'utf8');const splitHead="<<'R37C_CONCURRENT_SPLIT'\n",splitTail='\nR37C_CONCURRENT_SPLIT\n';const splitStart=runSource.indexOf(splitHead)+splitHead.length,splitEnd=runSource.indexOf(splitTail,splitStart);a(splitStart>=splitHead.length&&splitEnd>splitStart);const split=cp.spawnSync(process.execPath,['-',fixtureFile,checkdir],{input:runSource.slice(splitStart,splitEnd),encoding:'utf8'});a.equal(split.status,0,split.stderr);const aa=fs.readFileSync(p.join(checkdir,'registry-a.sql'),'utf8'),bb=fs.readFileSync(p.join(checkdir,'registry-b.sql'),'utf8');a.equal(aa.replace('SELECT pg_sleep(8);\n',''),bb);a(aa.includes('store_verified_enrollment')&&aa.includes('SET CONSTRAINTS ALL IMMEDIATE;'));console.log('R37C_REGISTRY_CONCURRENT_SQL_GENERATION=PASS');
insert+='source "$stage/r37c/run-registry-fixture.sh"\n';
const begin="emit_R11B(){ cat <<'R29_RUNNER_0'\n",end='\nR29_RUNNER_0\n}';const start=s.indexOf(begin)+begin.length,finish=s.indexOf(end,start);a(start>=begin.length&&finish>start);let r=s.slice(start,finish)+'\n';const old=sha(r);a.equal(old,'b60550047aeeeb99042e670cedcea6f4384c7e48f2e90fed771e25b371372b7e');
r=once(r,"pg_ctl -D \"$work/db\" -m fast -w stop\nphase=cleanup_and_publication",`pg_ctl -D "$work/db" -m fast -w stop
${insert}phase=cleanup_and_publication`);
r=once(r,'result=PASS_R36_APPLIED_REVIEW_AUTHORITY_ISOLATED','result=PASS_R37C_REGISTRY_STORAGE_ISOLATED');
r=once(r,'out="$root/persona-applied-delivery-review-authority-v1-pg17-isolated"','out="$root/persona-key-registry-storage-v1-pg17-isolated"');
r=once(r,'mkdir "$pubstage/r11b" "$pubstage/r31" "$pubstage/r36"','mkdir "$pubstage/r11b" "$pubstage/r31" "$pubstage/r36" "$pubstage/r37c"\ncp -R -- "$stage/r37c/"* "$pubstage/r37c/"');
r=once(r,'sha256sum r11b/* r31/* r36/* v1-*.mjs','sha256sum r11b/* r31/* r36/* r37c/*.sh r37c/*/* v1-*.mjs');
const syntax=cp.spawnSync('bash',['-n'],{input:r,encoding:'utf8'});a.equal(syntax.status,0,syntax.stderr);console.log('R37C_REGISTRY_INNER_SYNTAX=PASS');
s=s.slice(0,start)+r.slice(0,-1)+s.slice(finish);s=all(s,old,sha(r),3);
s=once(s,'run_fixture R11B PASS_R36_APPLIED_REVIEW_AUTHORITY_ISOLATED','run_fixture R11B PASS_R37C_REGISTRY_STORAGE_ISOLATED');
const marks=["R37C_REGISTRY_UNAPPROVED_INSTALL_DENIED=PASS","R37C_REGISTRY_INSTALL_ROLLBACK=PASS","R37C_REGISTRY_PRIVATE_ACL=PASS","R37C_REGISTRY_OWNER_FIXTURE=PASS","R37C_REGISTRY_CONCURRENT_SINGLE_CONSUMPTION=PASS","R37C_REGISTRY_OLD_ROWS_ACL=PASS","R37C_REGISTRY_RESTART_EXACT=PASS","R37C_REGISTRY_ISOLATED_CLUSTER_CLEANUP=PASS"];
s=once(s,' R36_RESTART_EXACT_REVIEW=PASS\n(cd "$td/03.civilization-development";',` R36_RESTART_EXACT_REVIEW=PASS ${marks.join(' ')}\n(cd "$td/03.civilization-development";`);
s=once(s,'"R36_RESTART_EXACT_REVIEW=PASS","R29_ORIGINAL_INPUTS_UNCHANGED=PASS"','"R36_RESTART_EXACT_REVIEW=PASS",'+marks.map(x=>JSON.stringify(x)).join(',')+',"R29_ORIGINAL_INPUTS_UNCHANGED=PASS"');
s=once(s,'R36_RESTART_EXACT_REVIEW=PASS\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS',`R36_RESTART_EXACT_REVIEW=PASS\\n${marks.join('\\n')}\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS`);
s=all(s,'PASS_R36_PG17_UNSEALED_REVIEW_AUTHORITY_ONLY','PASS_R37C_PG17_REGISTRY_OWNER_STORAGE_ONLY',3);
s=once(s,'FINAL_RESULT=HOLD_R36','FINAL_RESULT=HOLD_R37C_REGISTRY_STORAGE');
s=once(s,'PG_TEST_SCOPE=PG17_17_11_ISOLATED_R36_UNSEALED_REVIEW_AUTHORITY_ONLY','PG_TEST_SCOPE=PG17_17_11_ISOLATED_R37C_REGISTRY_OWNER_STORAGE_ONLY');
s=once(s,'echo R36_SEALED_APPROVAL=NOT_RUN','echo R36_SEALED_APPROVAL=NOT_RUN\necho R37C_RUNTIME_AUTHORIZATION=NOT_IMPLEMENTED\necho R37C_CONSUMPTION_DB=NOT_IMPLEMENTED');
s=all(s,'R22_R124_D4_R36_REVIEW_AUTHORITY_XXXXXXXX.txt','R22_R124_D4_R37C_REGISTRY_PG17_XXXXXXXX.txt',2);
s=all(s,'echo R124_D4_R36_APPLIED_REVIEW_AUTHORITY','echo R124_D4_R37C_REGISTRY_PG17',2);
s=once(s,'active="$state/r36-active"','active="$state/r37c-registry-pg17-active"');s=all(s,'R36_ACTIVE','R37C_REGISTRY_PG17_ACTIVE',2);s=once(s,'"$state/r36-completed-$cid"','"$state/r37c-registry-pg17-completed-$cid"');
s=once(s,'R36_RESTART_EXACT_REVIEW|R29_R11B_ASSERTIONS','R36_RESTART_EXACT_REVIEW|R37C_REGISTRY_UNAPPROVED_INSTALL_DENIED|R37C_REGISTRY_INSTALL_ROLLBACK|R37C_REGISTRY_PRIVATE_ACL|R37C_REGISTRY_OWNER_FIXTURE|R37C_REGISTRY_CONCURRENT_SINGLE_CONSUMPTION|R37C_REGISTRY_OLD_ROWS_ACL|R37C_REGISTRY_RESTART_EXACT|R37C_REGISTRY_ISOLATED_CLUSTER_CLEANUP|R29_R11B_ASSERTIONS');
s=once(s,"assert.equal(decode(x,id).pass,true);","assert.equal(decode(x,id).pass,true);"+"for(const marker of [\"R37C_REGISTRY_UNAPPROVED_INSTALL_DENIED=PASS\",\"R37C_REGISTRY_INSTALL_ROLLBACK=PASS\",\"R37C_REGISTRY_PRIVATE_ACL=PASS\",\"R37C_REGISTRY_OWNER_FIXTURE=PASS\",\"R37C_REGISTRY_CONCURRENT_SINGLE_CONSUMPTION=PASS\",\"R37C_REGISTRY_OLD_ROWS_ACL=PASS\",\"R37C_REGISTRY_RESTART_EXACT=PASS\",\"R37C_REGISTRY_ISOLATED_CLUSTER_CLEANUP=PASS\"]){const bad=Buffer.from(raw.toString('utf8').split('\\n').filter(line=>line!==marker).join('\\n'));const y={...x,StandardOutputContent:'R23_LOG_SHA256='+hash(bad)+'\\nR23_LOG_GZIP_B64='+zlib.gzipSync(bad).toString('base64')+'\\nR23_REMOTE_EXIT=0\\nR23_WRAPPER_END=YES\\n'};assert.equal(decode(y,id).pass,false);}console.log('R37C_REGISTRY_SSM_MISSING_MARKERS=PASS_8');");
fs.writeFileSync(out,s,{flag:'wx',mode:0o700});console.log('R37C_REGISTRY_DERIVED_RUNNER_SHA256='+sha(s));
