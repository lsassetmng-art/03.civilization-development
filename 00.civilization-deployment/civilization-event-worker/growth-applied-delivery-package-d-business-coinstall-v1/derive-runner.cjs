'use strict';
// Derive a split-business AWS fixture from the exact verified D transport runner.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),crypto=require('node:crypto'),cp=require('node:child_process'),os=require('node:os');
const [source,routing,dir,out]=process.argv.slice(2),sha=b=>crypto.createHash('sha256').update(b).digest('hex');let s=fs.readFileSync(source,'utf8');assert.equal(sha(s),'1f9fa029bec6335a96a739576b476d57f8b19a0e2f30a1ebd0ac0e7de313400a');
const one=(x,y,z)=>{assert.equal(x.split(y).length,2,'anchor:'+y.slice(0,100));return x.replace(y,()=>z)};
const begin="emit_R11B(){ cat <<'R29_RUNNER_0'\n",end='\nR29_RUNNER_0\n}',i=s.indexOf(begin)+begin.length,j=s.indexOf(end,i);assert(i>=begin.length&&j>i);let r=s.slice(i,j)+'\n';const old=sha(r);
const header='cat > "$stage/r37c/run-registry-fixture.sh" <<\'R37C_STAGE_PAYLOAD\'\n',h=r.indexOf(header)+header.length,k=r.indexOf('\nR37C_STAGE_PAYLOAD\n',h);assert(h>=header.length&&k>h);const oldRun=r.slice(h,k)+'\n';const pkg='growth-applied-delivery-package-d-business-coinstall-v1',rp='growth-applied-delivery-package-d-business-routing-v1',oldpkg='growth-applied-delivery-package-c-live-auth-integration-v3';
const anchor=`source "$stage/r37c/${oldpkg}/run-live-fixture.sh"\nsource "$stage/r37c/${oldpkg}/run-live-recovery.sh"\npg_ctl -D "$work/db" -m fast -w stop\n`;
const replacement=`source "$stage/r37c/${pkg}/split-fixture.sh"
source "$stage/r37c/${pkg}/run-live-fixture-fault.sh"
source "$stage/r37c/${rp}/run-live-recovery.sh"
d_check_cluster persona; d_check_cluster civilization
[[ $(reg -At -c 'SELECT (pg_control_system()).system_identifier::text') == "$oldid" && $(a_civ -At -c 'SELECT (pg_control_system()).system_identifier::text') != "$oldid" ]]
echo R37D_BUSINESS_SPLIT_WORKFLOW=PASS
for dside in persona civilization; do
 d_check_cluster "$dside"
 pg_ctl -D "$work/d-business/$dside/db" -m fast -w -t 30 stop >/dev/null
 [[ ! -e "$work/d-business/$dside/db/postmaster.pid" ]]
done
[[ -z $(find "$work/d-business" -name postmaster.pid -print -quit) ]]
rm -rf -- "$work/d-business"
echo R37D_BUSINESS_CLUSTER_CLEANUP=PASS
`;
const newRun=one(oldRun,anchor,replacement);r=r.slice(0,h)+newRun.slice(0,-1)+r.slice(k);r=one(r,sha(oldRun),sha(newRun));
// Extend both inner and outer cleanup allowlists, without touching live services.
r=one(r,'  for dside in p c; do\n   ddir="$work/d-physical/$dside/db"','  for drel in d-physical/p/db d-physical/c/db d-business/persona/db d-business/civilization/db; do\n   ddir="$work/$drel"');
const specs=[[rp,routing,['routes.mjs','live-fixture.mjs','live-stages.mjs','seed-live-actors.mjs','live-recovery-fixture.mjs','run-live-fixture.sh','run-live-recovery.sh','shell-routes.sh']],[pkg,dir,['split-fixture.sh','schema-compare.mjs','commit-cut.mjs','live-fixture-fault.mjs','run-live-fixture-fault.sh']]];let block='';for(const [p,d,names] of specs){block+=`mkdir -m 700 "$stage/r37c/${p}"\n`;for(const n of names){const b=fs.readFileSync(path.join(d,n),'utf8');assert(b.endsWith('\n')&&!b.includes('\nR37D_BUSINESS_STAGE\n'));const t=`$stage/r37c/${p}/${n}`;block+=`cat > "${t}" <<'R37D_BUSINESS_STAGE'\n${b}R37D_BUSINESS_STAGE\nprintf '%s  %s\\n' '${sha(b)}' "${t}" | sha256sum --quiet -c -\n`}}
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'r37d-business-stage-'));try{fs.mkdirSync(path.join(tmp,'r37c'));const v=cp.spawnSync('bash',['-eu'],{input:block,env:{...process.env,stage:tmp},encoding:'utf8'});assert.equal(v.status,0,v.stderr);for(const [p,d,ns] of specs)for(const n of ns)assert.equal(sha(fs.readFileSync(path.join(tmp,'r37c',p,n))),sha(fs.readFileSync(path.join(d,n))));console.log('R37D_BUSINESS_STAGE_MATERIALIZATION=PASS_13')}finally{fs.rmSync(tmp,{recursive:true,force:true})}
r=one(r,'source "$stage/r37c/run-registry-fixture.sh"\n',block+'source "$stage/r37c/run-registry-fixture.sh"\n');r=one(r,'result=PASS_R37D_PHYSICAL_TRANSPORT_PROBE_ISOLATED','result=PASS_R37D_BUSINESS_COINSTALL_ISOLATED');assert.equal(cp.spawnSync('bash',['-n'],{input:r}).status,0);s=s.slice(0,i)+r.slice(0,-1)+s.slice(j);assert.equal(s.split(old).length,4);s=s.split(old).join(sha(r));
s=one(s,'|| $dat == "$td/.tmp/d23b-r6."*/d-physical/c/db )','|| $dat == "$td/.tmp/d23b-r6."*/d-physical/c/db || $dat == "$td/.tmp/d23b-r6."*/d-business/persona/db || $dat == "$td/.tmp/d23b-r6."*/d-business/civilization/db )');
// Require the exact same pinned PG17 client binaries; no package or runtime modification.
assert.equal(s.split('for t in postgres initdb pg_ctl psql; do').length,4);s=s.replaceAll('for t in postgres initdb pg_ctl psql; do','for t in postgres initdb pg_ctl psql pg_dump pg_restore; do');
const marks=['R37D_BUSINESS_SCHEMA_EXACT=PASS','R37D_BUSINESS_SPLIT_HISTORY=PASS','R37D_BUSINESS_SPLIT_WORKFLOW=PASS','R37D_BUSINESS_CLUSTER_CLEANUP=PASS','R37D_BUSINESS_REAL_RELAY_COMMIT_CUT=PASS'],last='R37D_PHYSICAL_CLUSTER_CLEANUP=PASS';
s=one(s,' '+last+'\n(cd ',' '+last+' '+marks.join(' ')+'\n(cd ');s=one(s,JSON.stringify(last)+',"R29_ORIGINAL_INPUTS_UNCHANGED=PASS"',JSON.stringify(last)+','+marks.map(JSON.stringify).join(',')+',"R29_ORIGINAL_INPUTS_UNCHANGED=PASS"');s=one(s,last+'\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS',last+'\\n'+marks.join('\\n')+'\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS');s=one(s,JSON.stringify(last)+']){const bad',JSON.stringify(last)+','+marks.map(JSON.stringify).join(',')+']){const bad');s=one(s,'R37C_REGISTRY_SSM_MISSING_MARKERS=PASS_143','R37C_REGISTRY_SSM_MISSING_MARKERS=PASS_148');
s=s.replaceAll('PASS_R37D_PHYSICAL_TRANSPORT_PROBE_ISOLATED','PASS_R37D_BUSINESS_COINSTALL_ISOLATED').replaceAll('PASS_R37D_PG17_PHYSICAL_TRANSPORT_PROBE_C_COMMON_CLUSTER_REGRESSION_ONLY','PASS_R37D_PG17_BUSINESS_COINSTALL_ISOLATED_FIXTURE_ONLY').replaceAll('R37D_PHYSICAL_TRANSPORT_PROBE_C_COMMON_CLUSTER_REGRESSION_ONLY','R37D_BUSINESS_COINSTALL_ISOLATED_FIXTURE_ONLY').replaceAll('HOLD_R37D_PHYSICAL_TRANSPORT_PROBE','HOLD_R37D_BUSINESS_COINSTALL').replaceAll('R37D_PHYSICAL_TRANSPORT_PG17_R1','R37D_BUSINESS_COINSTALL_PG17_R1').replaceAll('R124_D4_R37D_PHYSICAL_TRANSPORT_PG17','R124_D4_R37D_BUSINESS_COINSTALL_PG17').replaceAll('r37d-physical-transport-pg17-r1','r37d-business-coinstall-pg17-r1');
fs.writeFileSync(out,s,{mode:0o700});console.log('R37D_BUSINESS_RUNNER_SHA256='+sha(s));
