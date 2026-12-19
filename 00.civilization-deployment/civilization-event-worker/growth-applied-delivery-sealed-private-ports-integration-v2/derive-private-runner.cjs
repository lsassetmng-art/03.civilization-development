// Derive an isolated runner only from the verified R37B storage runner and fixed private SQL bytes.
const fs=require('node:fs'),p=require('node:path'),a=require('node:assert/strict'),c=require('node:crypto');
const [input,ports,tests,out]=process.argv.slice(2);const sha=b=>c.createHash('sha256').update(b).digest('hex');
let s=fs.readFileSync(input,'utf8');a.equal(sha(s),'b6d2296567c7c72442cc6b2aa0dade5ac411c69f3ebc8338eb0913d831982240');
function once(s,x,y){a.equal(s.split(x).length,2,x);return s.replace(x,()=>y)}
function all(s,x,y,n){a.equal(s.split(x).length,n+1,x);return s.split(x).join(y)}
const fixed={'persona-sealed-authority.sql':'a83d13615f2d0189a7a12342f8f4146cfd131f1da2f3731dcb875d523c5e4037','civ-sealed-authority.sql':'c266868856d98a9a251877f9a2fa0ba9df3ee5eb0512ebd5dd29ccbd70149917','sealed-write.sql':'ef00fca901dbd9781d173dab15e9259a7f4f2c37825bfbd20630e5501fc84723','sealed-authority-pg.mjs':'15a313919b2449ced8f067d979bf82830145748001fa24629c993782cfda73a7'};
let insert='mkdir -m 700 "$stage/r37ports"\n';for(const f of [...Object.keys(fixed),'run-private-ports-fixture.sh','private-ports-fixture.test.mjs']){let b=fs.readFileSync(p.join(Object.hasOwn(fixed,f)?ports:tests,f),'utf8');if(Object.hasOwn(fixed,f))a.equal(sha(b),fixed[f]);if(f==='sealed-write.sql'){const corrected=fs.readFileSync(p.join(tests,'sealed-write-r2.sql'),'utf8');a.equal(sha(corrected),'4fa2d319794c820fe6ffb82fd6b74b1e8ecbf461614381f93e35707c6824bfcb');a.equal(corrected,b.replace('29b011334a4963475e60b8d29a6c61b225','29b011334a4963475e60b8d29a6db225'));b=corrected;}a(b.endsWith('\n')&&!b.split('\n').includes('R37P_PAYLOAD'));insert+=`cat > "$stage/r37ports/${f}" <<'R37P_PAYLOAD'\n${b}R37P_PAYLOAD\nprintf '%s  %s\\n' '${sha(b)}' "$stage/r37ports/${f}" | sha256sum --quiet -c -\n`;}
insert+='source "$stage/r37ports/run-private-ports-fixture.sh"\n';
const begin="emit_R11B(){ cat <<'R29_RUNNER_0'\n",end='\nR29_RUNNER_0\n}';const start=s.indexOf(begin)+begin.length,finish=s.indexOf(end,start);a(start>=begin.length&&finish>start);let runner=s.slice(start,finish)+'\n';const oldhash=sha(runner);
runner=once(runner,'source "$stage/r37b/run-storage-fixture.sh"\npg_ctl',`source "$stage/r37b/run-storage-fixture.sh"\n${insert}pg_ctl`);
runner=once(runner,'result=PASS_R37B_STORAGE_MIGRATION_ISOLATED','result=PASS_R37B_PRIVATE_PORTS_ISOLATED');
runner=once(runner,'out="$root/persona-applied-delivery-sealed-storage-v2-pg17-isolated"','out="$root/persona-applied-delivery-sealed-private-ports-v2-pg17-isolated"');
runner=once(runner,'mkdir "$pubstage/r11b" "$pubstage/r31" "$pubstage/r36" "$pubstage/r37b"','mkdir "$pubstage/r11b" "$pubstage/r31" "$pubstage/r36" "$pubstage/r37b" "$pubstage/r37ports"\ncp -- "$stage/r37ports/"* "$work/r37p-results.txt" "$pubstage/r37ports/"');
runner=once(runner,'sha256sum r11b/* r31/* r36/* r37b/* v1-*.mjs','sha256sum r11b/* r31/* r36/* r37b/* r37ports/* v1-*.mjs');
s=s.slice(0,start)+runner.slice(0,-1)+s.slice(finish);s=all(s,oldhash,sha(runner),3);
s=once(s,'run_fixture R11B PASS_R37B_STORAGE_MIGRATION_ISOLATED','run_fixture R11B PASS_R37B_PRIVATE_PORTS_ISOLATED');
const marks=['R37P_INSTALL_ROLLBACK_PASS=3','R37P_PRIVATE_TLS_PASS=12','R37P_RESTART_EXACT=PASS','R37P_OLD_EVIDENCE_ACL=PASS'];
s=once(s,' R37B_RESTART_EXACT_STORAGE=PASS\n(cd "$td/03.civilization-development";',` R37B_RESTART_EXACT_STORAGE=PASS ${marks.join(' ')}\n(cd "$td/03.civilization-development";`);
s=once(s,'"R37B_RESTART_EXACT_STORAGE=PASS","R29_ORIGINAL_INPUTS_UNCHANGED=PASS"','"R37B_RESTART_EXACT_STORAGE=PASS",'+marks.map(x=>JSON.stringify(x)).join(',')+',"R29_ORIGINAL_INPUTS_UNCHANGED=PASS"');
s=once(s,'R37B_RESTART_EXACT_STORAGE=PASS\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS',`R37B_RESTART_EXACT_STORAGE=PASS\\n${marks.join('\\n')}\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS`);
s=all(s,'PASS_R37B_PG17_SEALED_STORAGE_SYNTHETIC_ONLY','PASS_R37B_PG17_PRIVATE_PORTS_SQL_TLS_ACL_ONLY',3);
s=once(s,'FINAL_RESULT=HOLD_R37B_STORAGE','FINAL_RESULT=HOLD_R37B_PRIVATE_PORTS');
s=once(s,'PG_TEST_SCOPE=PG17_17_11_ISOLATED_R37B_STORAGE_SYNTHETIC_ONLY','PG_TEST_SCOPE=PG17_17_11_ISOLATED_R37B_PRIVATE_PORTS_SQL_TLS_ACL_ONLY');
s=once(s,'echo R37B_REAL_AUTH=NOT_RUN','echo R37B_REAL_AUTH=NOT_RUN\necho R37P_AUTHORIZED_WRITE=NOT_RUN');
s=all(s,'R22_R124_D4_R37B_SEALED_STORAGE_XXXXXXXX.txt','R22_R124_D4_R37B_PRIVATE_PORTS_R2_XXXXXXXX.txt',2);
s=all(s,'echo R124_D4_R37B_SEALED_STORAGE_MIGRATION','echo R124_D4_R37B_PRIVATE_PORTS_PG17_R2',2);
s=once(s,'active="$state/r37b-storage-active"','active="$state/r37b-private-ports-r2-active"');s=all(s,'R37B_STORAGE_ACTIVE','R37B_PRIVATE_PORTS_ACTIVE',2);s=once(s,'"$state/r37b-storage-completed-$cid"','"$state/r37b-private-ports-r2-completed-$cid"');
s=once(s,'R37B_RESTART_EXACT_STORAGE|R29_R11B_ASSERTIONS','R37B_RESTART_EXACT_STORAGE|R37P_INSTALL_ROLLBACK_PASS|R37P_PRIVATE_TLS_PASS|R37P_RESTART_EXACT|R37P_OLD_EVIDENCE_ACL|R29_R11B_ASSERTIONS');
fs.writeFileSync(out,s,{flag:'wx',mode:0o700});console.log('R37P_DERIVED_RUNNER_SHA256='+sha(s));
