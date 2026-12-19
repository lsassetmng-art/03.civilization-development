// Derive only the disposable AWS fixture runner. No production deployment or original modification.
const fs=require('fs'),c=require('crypto'),a=require('assert/strict'),p=require('path');
const [source,payload,bc,out]=process.argv.slice(2),sha=x=>c.createHash('sha256').update(x).digest('hex');
let s=fs.readFileSync(source,'utf8');a.equal(sha(s),'f0246befea1e2aaabd13cc677c09a095ed3a7ab9eeb2627f7fee1f5fae1e56a9');
const bcHashes={ 'README.md':'1df0013d2cc1fa358bae26888b6f7d64e6ddc755f173e5a024af820d3eb3139c','applied-approval.mjs':'c0a1e89ffe162d482478e664aebe190de7d131918af6b6c75ec9f29593dc2eca','applied-evidence.mjs':'3bb3ac63743d7a14733e268c860f51adb9a9e41664857225c51a89e5c7cbc548','consumption-chain.mjs':'8777d9a013a3ff0a9e4c7aa82f1d40cbc5c4d5de551f5223530efa36eab23e84','sealed-contract.test.mjs':'a442be704612885efba758c3600658b796a4110ae7a17c2002f4fac3786a092c','sealed-observation.mjs':'4e20e0ee6c422cd897ab200f325d8e1db8c0bad1390dbb8fdc5bea30e651b9fe','sealed-record.mjs':'3374c83d5478474b2449526628dc2af731ea0f57f1d85cb778462f4648deb541'};
function once(s,x,y){a.equal(s.split(x).length,2,x);return s.replace(x,()=>y)}
function all(s,x,y,n){a.equal(s.split(x).length,n+1,x);return s.split(x).join(y)}
const files=new Map();for(const [f,h] of Object.entries(bcHashes)){const b=fs.readFileSync(p.join(bc,f),'utf8');a.equal(sha(b),h);files.set(f,b);}
for(const f of ['sealed-storage-migration.sql','storage-fixture.test.mjs','run-storage-fixture.sh'])files.set(f,fs.readFileSync(p.join(payload,f),'utf8'));
let insert='mkdir -m 700 "$stage/r37b"\n';for(const [f,b] of files){a(b.endsWith('\n')&&!b.split('\n').includes('R37B_STORAGE_PAYLOAD'));insert+=`cat > "$stage/r37b/${f}" <<'R37B_STORAGE_PAYLOAD'\n${b}R37B_STORAGE_PAYLOAD\nprintf '%s  %s\\n' '${sha(b)}' "$stage/r37b/${f}" | sha256sum --quiet -c -\n`;}
insert+='source "$stage/r37b/run-storage-fixture.sh"\n';
const begin="emit_R11B(){ cat <<'R29_RUNNER_0'\n",end='\nR29_RUNNER_0\n}';const start=s.indexOf(begin)+begin.length,finish=s.indexOf(end,start);a(start>=begin.length&&finish>start);let runner=s.slice(start,finish)+'\n';a.equal(sha(runner),'b60550047aeeeb99042e670cedcea6f4384c7e48f2e90fed771e25b371372b7e');
runner=once(runner,"echo 'RESTART_EXACT_COMBINED_EVIDENCE=PASS'\npg_ctl",`echo 'RESTART_EXACT_COMBINED_EVIDENCE=PASS'\n${insert}pg_ctl`);
runner=once(runner,'result=PASS_R36_APPLIED_REVIEW_AUTHORITY_ISOLATED','result=PASS_R37B_STORAGE_MIGRATION_ISOLATED');
runner=once(runner,'out="$root/persona-applied-delivery-review-authority-v1-pg17-isolated"','out="$root/persona-applied-delivery-sealed-storage-v2-pg17-isolated"');
// Retain the new fixture sources in its disposable publication as evidence; the outer rehearsal deletes the scratch tree.
runner=once(runner,'mkdir "$pubstage/r11b" "$pubstage/r31" "$pubstage/r36"','mkdir "$pubstage/r11b" "$pubstage/r31" "$pubstage/r36" "$pubstage/r37b"\ncp -- "$stage/r37b/"* "$work/r37b-results.txt" "$pubstage/r37b/"');
runner=once(runner,'sha256sum r11b/* r31/* r36/* v1-*.mjs','sha256sum r11b/* r31/* r36/* r37b/* v1-*.mjs');
s=s.slice(0,start)+runner.slice(0,-1)+s.slice(finish);
s=all(s,'b60550047aeeeb99042e670cedcea6f4384c7e48f2e90fed771e25b371372b7e',sha(runner),3);
s=once(s,'run_fixture R11B PASS_R36_APPLIED_REVIEW_AUTHORITY_ISOLATED','run_fixture R11B PASS_R37B_STORAGE_MIGRATION_ISOLATED');
const marks=['R37B_UNAPPROVED_INSTALL_DENIED=PASS','R37B_MIGRATION_ROLLBACK=PASS','R37B_MIGRATION_OLD_ROWS_ACL=PASS','R37B_STORAGE_FIXTURE_PASS=11','R37B_RESTART_EXACT_STORAGE=PASS'];
s=once(s,' R36_RESTART_EXACT_REVIEW=PASS\n(cd "$td/03.civilization-development";',` R36_RESTART_EXACT_REVIEW=PASS ${marks.join(' ')}\n(cd "$td/03.civilization-development";`);
s=once(s,'"R36_RESTART_EXACT_REVIEW=PASS","R29_ORIGINAL_INPUTS_UNCHANGED=PASS"','"R36_RESTART_EXACT_REVIEW=PASS",'+marks.map(x=>JSON.stringify(x)).join(',')+',"R29_ORIGINAL_INPUTS_UNCHANGED=PASS"');
s=once(s,'R36_RESTART_EXACT_REVIEW=PASS\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS',`R36_RESTART_EXACT_REVIEW=PASS\\n${marks.join('\\n')}\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS`);
s=all(s,'PASS_R36_PG17_UNSEALED_REVIEW_AUTHORITY_ONLY','PASS_R37B_PG17_SEALED_STORAGE_SYNTHETIC_ONLY',3);
s=once(s,'FINAL_RESULT=HOLD_R36','FINAL_RESULT=HOLD_R37B_STORAGE');
s=once(s,'PG_TEST_SCOPE=PG17_17_11_ISOLATED_R36_UNSEALED_REVIEW_AUTHORITY_ONLY','PG_TEST_SCOPE=PG17_17_11_ISOLATED_R37B_STORAGE_SYNTHETIC_ONLY');
s=once(s,'echo R36_SEALED_APPROVAL=NOT_RUN','echo R36_SEALED_APPROVAL=NOT_RUN\necho R37B_STORAGE_FIXTURE_SCOPE=SYNTHETIC_SIGNED_OWNER_ONLY\necho R37B_REAL_AUTH=NOT_RUN\necho R37C_CONSUMPTION_DB=NOT_IMPLEMENTED');
s=all(s,'R22_R124_D4_R36_REVIEW_AUTHORITY_XXXXXXXX.txt','R22_R124_D4_R37B_SEALED_STORAGE_XXXXXXXX.txt',2);
s=all(s,'echo R124_D4_R36_APPLIED_REVIEW_AUTHORITY','echo R124_D4_R37B_SEALED_STORAGE_MIGRATION',2);
s=once(s,'active="$state/r36-active"','active="$state/r37b-storage-active"');s=all(s,'R36_ACTIVE','R37B_STORAGE_ACTIVE',2);s=once(s,'"$state/r36-completed-$cid"','"$state/r37b-storage-completed-$cid"');
s=once(s,'R36_RESTART_EXACT_REVIEW|R29_R11B_ASSERTIONS','R36_RESTART_EXACT_REVIEW|R37B_UNAPPROVED_INSTALL_DENIED|R37B_MIGRATION_ROLLBACK|R37B_MIGRATION_OLD_ROWS_ACL|R37B_STORAGE_FIXTURE_PASS|R37B_RESTART_EXACT_STORAGE|R29_R11B_ASSERTIONS');
fs.writeFileSync(out,s,{flag:'wx',mode:0o700});console.log('R37B_DERIVED_RUNNER_SHA256='+sha(s));
