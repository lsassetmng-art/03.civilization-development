'use strict';
// Derive from exact R3 runner; do not alter domain SQL or original fixture bodies.
const fs=require('node:fs'),path=require('node:path'),assert=require('node:assert/strict'),crypto=require('node:crypto'),cp=require('node:child_process'),os=require('node:os');
const [source,dir,out]=process.argv.slice(2),sha=b=>crypto.createHash('sha256').update(b).digest('hex');let s=fs.readFileSync(source,'utf8');assert.equal(sha(s),'ca34bf0b8b414c0f4dba3e4f8c42c7f91e1ac1c62bf1bd3eba1e3c60c51cfc23');
const one=(x,y,z)=>{assert.equal(x.split(y).length,2,'anchor:'+y.slice(0,120));return x.replace(y,()=>z)};
const begin="emit_R11B(){ cat <<'R29_RUNNER_0'\n",end='\nR29_RUNNER_0\n}',i=s.indexOf(begin)+begin.length,j=s.indexOf(end,i);assert(i>=begin.length&&j>i);let r=s.slice(i,j)+'\n';const old=sha(r);
const header='cat > "$stage/r37c/run-registry-fixture.sh" <<\'R37C_STAGE_PAYLOAD\'\n',h=r.indexOf(header)+header.length,k=r.indexOf('\nR37C_STAGE_PAYLOAD\n',h);assert(h>=header.length&&k>h);const oldRun=r.slice(h,k)+'\n',pkg='growth-applied-delivery-package-d-physical-transport-v1';
const newRun=one(oldRun,'pg_ctl -D "$work/db" -m fast -w stop\n[[ ! -e $work/db/postmaster.pid && ! -e $work/db-r36/postmaster.pid ]]\n','pg_ctl -D "$work/db" -m fast -w stop\n[[ ! -e $work/db/postmaster.pid && ! -e $work/db-r36/postmaster.pid ]]\nsource "$stage/r37c/'+pkg+'/run-physical-probe.sh"\n');r=r.slice(0,h)+newRun.slice(0,-1)+r.slice(k);r=one(r,sha(oldRun),sha(newRun));
// R3 finish must not remove an unconfirmed new postmaster, even if the inner trap failed.
const stopGuard=`  for dside in p c; do
   ddir="$work/d-physical/$dside/db"
   if [[ -f "$ddir/postmaster.pid" ]]; then
    if [[ -L "$ddir" || $(realpath -e "$ddir") != "$ddir" || $(sed -n '2p' "$ddir/postmaster.pid") != "$ddir" ]] || ! pg_ctl -D "$ddir" -m fast -w -t 30 stop; then
     echo CLEANUP=D_CLUSTER_RETAINED_SHUTDOWN_UNCONFIRMED; rc=1; work=''; break
    fi
   fi
  done
  if [ -n "$work" ] && [ -f "$work/db/postmaster.pid" ]; then`;
r=one(r,'  if [ -f "$work/db/postmaster.pid" ]; then',stopGuard);
const names=['cluster-evidence.mjs','loopback-fault-proxy.mjs','pg-transport-fixture.mjs','run-physical-probe.sh'];let block=`mkdir -m 700 "$stage/r37c/${pkg}"\n`;
for(const n of names){const b=fs.readFileSync(path.join(dir,n),'utf8');assert(b.endsWith('\n')&&!b.includes('\nR37D_STAGE_PAYLOAD\n'));const target=`$stage/r37c/${pkg}/${n}`;block+=`cat > "${target}" <<'R37D_STAGE_PAYLOAD'\n${b}R37D_STAGE_PAYLOAD\nprintf '%s  %s\\n' '${sha(b)}' "${target}" | sha256sum --quiet -c -\n`}
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'r37d-stage-'));try{fs.mkdirSync(path.join(tmp,'r37c'));const v=cp.spawnSync('bash',['-eu'],{input:block,env:{...process.env,stage:tmp},encoding:'utf8'});assert.equal(v.status,0,v.stderr);for(const n of names)assert.equal(sha(fs.readFileSync(path.join(tmp,'r37c',pkg,n))),sha(fs.readFileSync(path.join(dir,n))));console.log('R37D_STAGE_MATERIALIZATION=PASS_'+names.length)}finally{fs.rmSync(tmp,{recursive:true,force:true})}
r=one(r,'source "$stage/r37c/run-registry-fixture.sh"\n',block+'source "$stage/r37c/run-registry-fixture.sh"\n');r=one(r,'result=PASS_R37C_PACKAGE_C_LIVE_AUTH_ISOLATED','result=PASS_R37D_PHYSICAL_TRANSPORT_PROBE_ISOLATED');assert.equal(cp.spawnSync('bash',['-n'],{input:r}).status,0);s=s.slice(0,i)+r.slice(0,-1)+s.slice(j);assert.equal(s.split(old).length,4);s=s.split(old).join(sha(r));
// Exact additional cleanup paths under R11B's private work root only.
s=one(s,'|| $dat == "$td/.tmp/d23b-r11d."*/db )','|| $dat == "$td/.tmp/d23b-r11d."*/db || $dat == "$td/.tmp/d23b-r6."*/d-physical/p/db || $dat == "$td/.tmp/d23b-r6."*/d-physical/c/db )');
const marks=['R37D_PHYSICAL_CLUSTER_IDENTITY=PASS','R37D_PHYSICAL_TLS_ACL=PASS','R37D_PG_COMMIT_RESPONSE_CUT_BOTH=PASS','R37D_PG_COMMIT_REQUEST_CUT_BOTH=PASS','R37D_PG_DUPLICATE_EVIDENCE_DENIED=PASS','R37D_PHYSICAL_INDEPENDENT_RESTART_EXACT=PASS','R37D_PHYSICAL_CLUSTER_CLEANUP=PASS'],last='R37C_C_LIVE_RECOVERY_TLS_EXACT_24=PASS';
s=one(s,' '+last+'\n(cd ',' '+last+' '+marks.join(' ')+'\n(cd ');s=one(s,JSON.stringify(last)+',"R29_ORIGINAL_INPUTS_UNCHANGED=PASS"',JSON.stringify(last)+','+marks.map(JSON.stringify).join(',')+',"R29_ORIGINAL_INPUTS_UNCHANGED=PASS"');s=one(s,last+'\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS',last+'\\n'+marks.join('\\n')+'\\nR29_ORIGINAL_INPUTS_UNCHANGED=PASS');s=one(s,JSON.stringify(last)+']){const bad',JSON.stringify(last)+','+marks.map(JSON.stringify).join(',')+']){const bad');s=one(s,'R37C_REGISTRY_SSM_MISSING_MARKERS=PASS_136','R37C_REGISTRY_SSM_MISSING_MARKERS=PASS_'+(136+marks.length));
s=s.replaceAll('PASS_R37C_PACKAGE_C_LIVE_AUTH_ISOLATED','PASS_R37D_PHYSICAL_TRANSPORT_PROBE_ISOLATED').replaceAll('PASS_R37C_PG17_PACKAGE_C_LIVE_AB_AUTH_HTTPS_FIXTURE_ONLY','PASS_R37D_PG17_PHYSICAL_TRANSPORT_PROBE_C_COMMON_CLUSTER_REGRESSION_ONLY').replaceAll('R37C_PACKAGE_C_LIVE_AB_AUTH_HTTPS_FIXTURE_ONLY','R37D_PHYSICAL_TRANSPORT_PROBE_C_COMMON_CLUSTER_REGRESSION_ONLY').replaceAll('HOLD_R37C_PACKAGE_C_LIVE_AUTH','HOLD_R37D_PHYSICAL_TRANSPORT_PROBE').replaceAll('R37C_PACKAGE_C_LIVE_AUTH_PG17_R3','R37D_PHYSICAL_TRANSPORT_PG17_R1').replaceAll('R124_D4_R37C_PACKAGE_C_LIVE_AUTH_PG17','R124_D4_R37D_PHYSICAL_TRANSPORT_PG17').replaceAll('r37c-package-c-live-auth-pg17-r3','r37d-physical-transport-pg17-r1');
fs.writeFileSync(out,s,{mode:0o700});console.log('R37D_RUNNER_SHA256='+sha(s));
