'use strict';
const fs=require('node:fs'),c=require('node:crypto'),a=require('node:assert/strict'),cp=require('node:child_process');
const [src,out]=process.argv.slice(2),sha=b=>c.createHash('sha256').update(b).digest('hex');
let s=fs.readFileSync(src,'utf8');a.equal(sha(s),'3e9f12ee786f2d52809e729ea1246dec74d78ca0f21696cf28954c107110cb3f');
function one(x,y){a.equal(s.split(x).length,2,'anchor:'+x.slice(0,80));s=s.replace(x,()=>y)}
one(' local want=$1 m u\n',' local want=$1 mode=${2:-needed} m u\n [[ $mode == needed || $mode == all ]] || stop MEMORY_POLICY\n');
const early='if ((m>=want)); then return 0; fi';a.equal(s.split(early).length,3);s=s.replaceAll(early,'if ((m>=want)) && [[ $mode == needed ]]; then return 0; fi');
one(' stop MEMORY_GATE_AFTER_AUTHORIZED_STOP\n}\nrestore_services(){',' if ((m>=want)); then return 0; fi\n stop MEMORY_GATE_AFTER_AUTHORIZED_STOP\n}\nverify_test_quiet(){\n local u\n for u in "${units[@]}"; do\n  read_unit "$u" || stop SERVICE_STATE_QUERY_FAILED\n  if [[ ${initial_state[$u]:-} == active ]]; then\n   unit_quiet "$u" || stop DEV_SERVICE_NOT_QUIESCENT\n  else\n   [[ $U_STATE == "${initial_state[$u]:-}" && $U_MAIN == 0 && $U_CTL == 0 ]] || stop DEV_SERVICE_STATE_CHANGED\n   if [[ -n $U_GROUP ]]; then group_empty "$U_GROUP" || stop DEV_SERVICE_NOT_QUIESCENT; fi\n  fi\n done\n echo R37D_TEST_WEB_QUIESCENCE=PASS\n}\nrestore_services(){');
one('snapshot_services\nensure_memory 393216\n','snapshot_services\nensure_memory 393216 all\nverify_test_quiet\n');
one('phase="governance_$id"; ensure_memory 393216','phase="governance_$id"; verify_test_quiet; ensure_memory 393216');
const mark='R37D_TEST_WEB_QUIESCENCE=PASS',old='R37D_SUPERVISOR_ROOT_RELEASE=PASS';
const quoted=JSON.stringify(old);a.equal(s.split(quoted).length,3);s=s.replaceAll(quoted,quoted+','+JSON.stringify(mark));
one(old+'\\n',old+'\\n'+mark+'\\n');one('R37C_REGISTRY_SSM_MISSING_MARKERS=PASS_161','R37C_REGISTRY_SSM_MISSING_MARKERS=PASS_162');
// R3 changes only the pinned root service code, not the R11B business fixture or any SQL.
const dir=__dirname;
function rootBlock(file,oldPin,newName){const start='cat > "$release/'+file+'" <<\'R37D_ROOT_CODE\'\n',i=s.indexOf(start);a(i>=0);const at=i+start.length,end=s.indexOf('R37D_ROOT_CODE\n',at);a(end>at);const original=s.slice(at,end);a.equal(sha(original),oldPin);const next=fs.readFileSync(require('node:path').join(dir,newName),'utf8');a(next.endsWith('\n')&&!next.includes('\nR37D_ROOT_CODE\n'));const before=s.slice(i,end),after=start+next;one(before,after);one("'"+oldPin+"' \"$release/"+file+"\"", "'"+sha(next)+"' \"$release/"+file+"\"");return {old:oldPin,next:sha(next),file};}
const changes=[rootBlock('growth-applied-delivery-package-d-service-transport-v1/role-ipc.mjs','4a1d4ba15424ee7a273732a4477e7ad74175030f93f153aca4f0be77c3d3ec89','role-ipc.mjs'),rootBlock('growth-applied-delivery-package-d-service-supervisor-v1/supervisor.mjs','fc220afb699352c7b80da289f2a31322fd80e84d9b0e689b793c930a57e1965a','supervisor.mjs')];
const manifest=fs.readFileSync(require('node:path').join(dir,'ROOT_CODE.sha256'),'utf8');let oldManifest=manifest;for(const x of changes)oldManifest=oldManifest.replace(x.next+'  '+x.file,x.old+'  '+x.file);a.equal(sha(oldManifest),'3456ee87f1044cc58b68e9eb790d4af663052e23ff7d803022b1e27668e59af0');rootBlock('CODE.sha256','3456ee87f1044cc58b68e9eb790d4af663052e23ff7d803022b1e27668e59af0','ROOT_CODE.sha256');
one("grep -E '^R37D_SUPERVISOR_(BROKER_(READY|CLOSED|HOLD)|REASON=)'", "grep -E '^R37D_SUPERVISOR_(BROKER_(READY|CLOSED|HOLD)|REASON=)|^R37D_ROLE_TX_FAILURE=(issuer|dispatch|peer|relay)\\|(lock|check|readFence|readAttempt|authority\\.(read|readApproval|readInitialHistory|requirePin|session|active|actor|target)|ledger\\.(read|readDispatch|claim|record|claimDispatch)|reservation\\.(read|reservePrepared)|write)\\|(ROLLED_BACK|UNKNOWN)$'");
console.log('R3_ROOT_OVERLAY=PASS_2');
// Distinct local report and receipt namespace. Frozen fixture result identifiers unchanged.
s=s.replaceAll('R37D_BUSINESS_SERVICE_PG17_R1','R37D_BUSINESS_SERVICE_PG17_R3_TX_ABORT').replaceAll('r37d-business-service-pg17-r1','r37d-business-service-pg17-r3-tx-abort');
const begin=s.indexOf('ensure_memory(){'),end=s.indexOf('cleanup_test(){',begin);a(begin>0&&end>begin);const functions=s.slice(begin,end);
const mock=`set -Eeuo pipefail
units=(a b c); declare -A initial_state initial_group states
stopped=(); stage=$(mktemp -d); trap 'rm -rf "$stage"' EXIT
for u in "\${units[@]}"; do initial_state[$u]=active; initial_group[$u]=/mock/$u; states[$u]=active; done
mem(){ echo "$MEM"; }; stop(){ echo "HOLD=$1"; exit 2; }
read_unit(){ U_STATE=\${states[$1]}; U_MAIN=0; U_CTL=0; U_GROUP=/mock/$1; [[ $U_STATE != active ]] || U_MAIN=1; }
unit_running(){ [[ $U_STATE == active ]]; }; unit_quiet(){ [[ $U_STATE == inactive ]]; }; group_empty(){ return 0; }; log_unit(){ :; }
wait_unit(){ read_unit "$1"; if [[ $2 == quiet ]]; then unit_quiet "$1"; else unit_running; fi; }
timeout(){ [[ $2 == systemctl ]]; local op=$3 u=$4; echo "MOCK_$op=$u"; if [[ $op == stop ]]; then [[ $u != "\${FAIL:-}" ]] || return 1; states[$u]=inactive; else states[$u]=active; fi; }
`;
function test(body,rc,check){const r=cp.spawnSync('bash',['-c',mock+functions+'\n'+body],{encoding:'utf8'});a.equal(r.status,rc,r.stdout+r.stderr);check(r.stdout);}
test('MEM=500000; ensure_memory 393216 all; verify_test_quiet; restore_services',0,t=>{for(const x of ['MOCK_stop=a','MOCK_stop=b','MOCK_stop=c',mark,'MOCK_start=c','MOCK_start=b','MOCK_start=a'])a(t.includes(x));a(t.indexOf('MOCK_start=c')<t.indexOf('MOCK_start=a'));});
test('MEM=500000; ensure_memory 393216',0,t=>a(!t.includes('MOCK_stop=')));
test('MEM=100000; ensure_memory 393216 all',2,t=>{a(t.includes('MOCK_stop=c'));a(t.includes('HOLD=MEMORY_GATE_AFTER_AUTHORIZED_STOP'));});
test('MEM=500000; FAIL=b; trap \'restore_services; rm -rf "$stage"\' EXIT; ensure_memory 393216 all',2,t=>{a(t.includes('HOLD=DEV_SERVICE_STOP_FAILED'));a(t.includes('MOCK_start=a'));a(!t.includes('MOCK_stop=c'));});
test('MEM=500000; initial_state[b]=inactive; states[b]=inactive; ensure_memory 393216 all; verify_test_quiet; restore_services',0,t=>{a(!t.includes('MOCK_stop=b'));a(!t.includes('MOCK_start=b'));});
test('MEM=500000; ensure_memory 393216 all; states[c]=active; verify_test_quiet',2,t=>a(t.includes('HOLD=DEV_SERVICE_NOT_QUIESCENT')));
a.equal(cp.spawnSync('bash',['-n'],{input:s}).status,0);fs.writeFileSync(out,s,{mode:0o700});console.log('QUIESCE_POLICY_TEST=PASS_6');console.log('DERIVED_RUNNER_SHA256='+sha(s));
