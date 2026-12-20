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
fs.mkdirSync(checkdir,{mode:0o700});const t=cp.spawnSync('bash',['-euc',insert],{env:{...process.env,stage:checkdir},encoding:'utf8'});a.equal(t.status,0,t.stderr);for(const [rel,h] of Object.entries(manifest))a.equal(sha(fs.readFileSync(p.join(checkdir,'r37c',rel))),h,rel);console.log('R37C_V4_STAGE_MATERIALIZATION=PASS_'+Object.keys(manifest).length);
// One corrupted file is rejected by the same digest check used by the generated remote block.
const rel=Object.keys(manifest)[0],bad=p.join(checkdir,'r37c',rel);fs.appendFileSync(bad,'\nCORRUPTED\n');const neg=cp.spawnSync('sha256sum',['--quiet','-c','-'],{input:`${manifest[rel]}  ${bad}\n`,encoding:'utf8'});a.equal(neg.status,1);console.log('R37C_V4_STAGE_TAMPER_DENIED=PASS');
insert+='source "$stage/r37c/run-v4-fixture.sh"\n';
const begin="emit_R11B(){ cat <<'R29_RUNNER_0'\n",end='\nR29_RUNNER_0\n}';const start=s.indexOf(begin)+begin.length,finish=s.indexOf(end,start);a(start>=begin.length&&finish>start);let r=s.slice(start,finish)+'\n';const old=sha(r);a.equal(old,'b60550047aeeeb99042e670cedcea6f4384c7e48f2e90fed771e25b371372b7e');
// Capture only verified synthetic grantor claims before the R36 HTTPS fixture closes; old checks and counts stay unchanged.
r=once(r," await finishR31Tests();\n console.log('D23B_R6_COMBINED_TLS_PASS='+n);",` await finishR31Tests();
 const r37cGrantor=(await sql('persona_fixture',"SELECT * FROM persona_admin.appointment_event WHERE event_id='aaaaaaaa-0000-4000-8000-000000000001'")).rows[0];
 assert.equal(r37cGrantor.role_code,'appointment_admin');
 const r37cClaims=await authVerifier.verifyAccessToken(token({sub:r37cGrantor.subject_persona_user_id,session_id:r37cGrantor.actor_persona_session_id}));
 assert.equal(r37cClaims.aal,'aal2');assert.equal(r37cClaims.sub,r37cGrantor.subject_persona_user_id);assert.equal(r37cClaims.session_id,r37cGrantor.actor_persona_session_id);
 (await import('node:fs')).writeFileSync(work+'/r37c-grantor-claims.json',JSON.stringify(r37cClaims),{flag:'wx',mode:0o600});
 console.log('D23B_R6_COMBINED_TLS_PASS='+n);`);
r=once(r,"echo 'RESTART_EXACT_COMBINED_EVIDENCE=PASS'\npg_ctl",`echo 'RESTART_EXACT_COMBINED_EVIDENCE=PASS'\n${insert}pg_ctl`);
r=once(r,'result=PASS_R36_APPLIED_REVIEW_AUTHORITY_ISOLATED','result=PASS_R37C_V4_APPOINTMENT_STORAGE_ISOLATED');
r=once(r,'out="$root/persona-applied-delivery-review-authority-v1-pg17-isolated"','out="$root/persona-execution-appointment-storage-v4-pg17-isolated"');
r=once(r,'mkdir "$pubstage/r11b" "$pubstage/r31" "$pubstage/r36"','mkdir "$pubstage/r11b" "$pubstage/r31" "$pubstage/r36" "$pubstage/r37c"\ncp -R -- "$stage/r37c/"* "$pubstage/r37c/"\ncp -- "$work/r37c-results.txt" "$pubstage/r37c/"');
r=once(r,'sha256sum r11b/* r31/* r36/* v1-*.mjs','sha256sum r11b/* r31/* r36/* r37c/*.sh r37c/*.mjs r37c/*.txt r37c/*/* v1-*.mjs');
s=s.slice(0,start)+r.slice(0,-1)+s.slice(finish);s=all(s,old,sha(r),3);
s=once(s,'run_fixture R11B PASS_R36_APPLIED_REVIEW_AUTHORITY_ISOLATED','run_fixture R11B PASS_R37C_V4_APPOINTMENT_STORAGE_ISOLATED');
const marks=['R37C_V4_UNAPPROVED_INSTALL_DENIED=PASS','R37C_V4_INSTALL_ROLLBACK=PASS','R37C_V4_CATALOG_AND_UNGUARDED_INSERT_DENIED=PASS','R37C_V4_OWNER_FIXTURE_PASS=12','R37C_V4_OLD_ROWS_ACL=PASS','R37C_V4_RESTART_EXACT=PASS'];
s=once(s,' R36_RESTART_EXACT_REVIEW=PASS\n(cd "$td/03.civilization-development";',` R36_RESTART_EXACT_REVIEW=PASS ${marks.join(' ')}\n(cd "$td/03.civilization-development";`);
s=once(s,'"R36_RESTART_EXACT_REVIEW=PASS","R29_ORIGINAL_INPUTS_UNCHANGED=PASS"','"R36_RESTART_EXACT_REVIEW=PASS",'+marks.map(x=>JSON.stringify(x)).join(',')+',"R29_ORIGINAL_INPUTS_UNCHANGED=PASS"');
s=once(s,'R36_RESTART_EXACT_REVIEW=PASS\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS',`R36_RESTART_EXACT_REVIEW=PASS\\n${marks.join('\\n')}\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS`);
s=all(s,'PASS_R36_PG17_UNSEALED_REVIEW_AUTHORITY_ONLY','PASS_R37C_PG17_V4_APPOINTMENT_OWNER_STORAGE_ONLY',3);
s=once(s,'FINAL_RESULT=HOLD_R36','FINAL_RESULT=HOLD_R37C_V4_APPOINTMENT_STORAGE');
s=once(s,'PG_TEST_SCOPE=PG17_17_11_ISOLATED_R36_UNSEALED_REVIEW_AUTHORITY_ONLY','PG_TEST_SCOPE=PG17_17_11_ISOLATED_R37C_V4_APPOINTMENT_OWNER_STORAGE_ONLY');
s=once(s,'echo R36_SEALED_APPROVAL=NOT_RUN','echo R36_SEALED_APPROVAL=NOT_RUN\necho R37C_RUNTIME_AUTHORIZATION=NOT_IMPLEMENTED\necho R37C_CONSUMPTION_DB=NOT_IMPLEMENTED');
s=all(s,'R22_R124_D4_R36_REVIEW_AUTHORITY_XXXXXXXX.txt','R22_R124_D4_R37C_V4_APPOINTMENT_XXXXXXXX.txt',2);
s=all(s,'echo R124_D4_R36_APPLIED_REVIEW_AUTHORITY','echo R124_D4_R37C_APPOINTMENT_PG17',2);
s=once(s,'active="$state/r36-active"','active="$state/r37c-v4-appointment-active"');s=all(s,'R36_ACTIVE','R37C_V4_APPOINTMENT_ACTIVE',2);s=once(s,'"$state/r36-completed-$cid"','"$state/r37c-v4-appointment-completed-$cid"');
s=once(s,'R36_RESTART_EXACT_REVIEW|R29_R11B_ASSERTIONS','R36_RESTART_EXACT_REVIEW|R37C_V4_UNAPPROVED_INSTALL_DENIED|R37C_V4_INSTALL_ROLLBACK|R37C_V4_CATALOG_AND_UNGUARDED_INSERT_DENIED|R37C_V4_OWNER_FIXTURE_PASS|R37C_V4_OLD_ROWS_ACL|R37C_V4_RESTART_EXACT|R29_R11B_ASSERTIONS');
fs.writeFileSync(out,s,{flag:'wx',mode:0o700});console.log('R37C_V4_DERIVED_RUNNER_SHA256='+sha(s));
