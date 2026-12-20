// Derive a new isolated runner from the byte-pinned successful R37A runner.
// The original remains unchanged. No host identifiers/credentials are embedded in this module.
const fs=require('node:fs'),a=require('node:assert/strict'),c=require('node:crypto'),p=require('node:path');
const [input,bc,payload,out]=process.argv.slice(2),sha=b=>c.createHash('sha256').update(b).digest('hex');
let s=fs.readFileSync(input,'utf8');a.equal(sha(s),'0d8d07a1b9c20871832d040225fe818ce2a0c883c62ea7aac7c07a95708de640');
function once(t,x,y){a.equal(t.split(x).length,2,`derive anchor: ${x.slice(0,100)}`);return t.replace(x,()=>y)}
function all(t,x,y,n){a.equal(t.split(x).length,n+1,`derive count: ${x.slice(0,100)}`);return t.split(x).join(y)}
const begin="emit_remote(){ cat <<'R37A_REMOTE_EOF'\n",end='\nR37A_REMOTE_EOF\n}';const start=s.indexOf(begin)+begin.length,finish=s.indexOf(end,start);a(start>=begin.length&&finish>start);let r=s.slice(start,finish)+'\n';a.equal(sha(r),'0d91f36a23e02f15043514b932c18cc34c018a8920e1654f6877c535a4f24c89');
let setup='mkdir -m 700 "$clone/growth-applied-delivery-sealed-contract-v1" "$clone/r37b-owner-bridge"\n';
const files=[...['applied-approval.mjs','applied-evidence.mjs','sealed-observation.mjs'].map(f=>[bc,f,'growth-applied-delivery-sealed-contract-v1']),...['owner-bridge.mjs','observe-fixture.mjs','derive-source.cjs','original-observation-bytes.mjs'].map(f=>[payload,f,'r37b-owner-bridge'])];
for(const [base,f,d] of files){const bytes=fs.readFileSync(p.join(base,f)),dst=`$clone/${d}/${f}`;setup+=`printf '%s' '${bytes.toString('base64')}' | base64 -d > "${dst}"\nprintf '%s  %s\\n' '${sha(bytes)}' "${dst}" | sha256sum --quiet -c -\nchmod 400 "${dst}"\n`;}
setup+='printf \'%s  %s\\n\' \'9afd12d6c45d5119dbc5cfceea45f498ad1b88b7733b56da9250b849dfddbbbe\' "$clone/original-signature.mjs" \'d7a30813c2708531a950fd91f3729d5c9bd3260a86ad8b8dc2d4b9d1d2c7edae\' "$clone/event-signature.mjs" | sha256sum --quiet -c -\nchown -R "$uid:$gid" "$clone/growth-applied-delivery-sealed-contract-v1" "$clone/r37b-owner-bridge"\nasuser node "$clone/r37b-owner-bridge/derive-source.cjs" "$clone/verify-producer-seal.mjs" "$clone/verify-producer-seal-r37b.mjs"\nasuser node --check "$clone/verify-producer-seal-r37b.mjs"\n';
r=once(r,'start_db\nphase=before',setup+'start_db\nphase=before');
r=all(r,'asuser node "$clone/verify-producer-seal.mjs" "$clone/pgbin/psql" "$clone/sock" "$clone" sealed','asuser node "$clone/verify-producer-seal-r37b.mjs" "$clone/pgbin/psql" "$clone/sock" "$clone" sealed',2);
r=once(r,'phase=restart\nstop_db','phase=owner_bridge\nasuser node "$clone/r37b-owner-bridge/observe-fixture.mjs" "$clone" first\nphase=restart\nstop_db');
r=once(r,'mv "$clone/r33-seal-observation.json" "$clone/r33-seal-observation.first.json"','mv "$clone/r33-seal-observation.json" "$clone/r33-seal-observation.first.json"\nmv "$clone/r37b-source-bytes.json" "$clone/r37b-source-bytes.first.json"');
r=once(r,'asuser node "$clone/r37a-check.mjs" "$clone/pgbin/psql" "$clone" restart\nstop_db','asuser node "$clone/r37a-check.mjs" "$clone/pgbin/psql" "$clone" restart\ncmp -s "$clone/r37b-source-bytes.first.json" "$clone/r37b-source-bytes.json" || stop R37O_SOURCE_BYTES_DRIFT\nasuser node "$clone/r37b-owner-bridge/observe-fixture.mjs" "$clone" restart\nstop_db');
// Guard terminal log: new markers are required in addition to all original R37A markers.
r=once(r,"PASS_R37A_ISOLATED_SEAL_AND_TRANSPORT_HOLD","PASS_R37B_ISOLATED_REAL_SEAL_OWNER_PAIR");
s=s.slice(0,start)+r.slice(0,-1)+s.slice(finish);
s=once(s,"'0d91f36a23e02f15043514b932c18cc34c018a8920e1654f6877c535a4f24c89' \"$work/remote.sh\"",`'${sha(r)}' "$work/remote.sh"`);
s=all(s,'PASS_R37A_ISOLATED_SEAL_AND_TRANSPORT_HOLD','PASS_R37B_ISOLATED_REAL_SEAL_OWNER_PAIR',2);
const marks=['R37O_ORIGINAL_CANONICAL_BYTES=PASS','R37O_OWNER_BYTES=PASS','R37O_PAIR_VERIFY=PASS','R37O_NEGATIVE_CONTRACT=PASS','R37O_RESTART_EVIDENCE=PASS'];
s=once(s,'"FINAL_RESULT=PASS_R37B_ISOLATED_REAL_SEAL_OWNER_PAIR"].every',marks.map(x=>JSON.stringify(x)).join(',')+',"FINAL_RESULT=PASS_R37B_ISOLATED_REAL_SEAL_OWNER_PAIR"].every');
s=once(s,'FINAL_RESULT=PASS_R37B_ISOLATED_REAL_SEAL_OWNER_PAIR\\n");let x=',marks.join('\\n')+'\\nFINAL_RESULT=PASS_R37B_ISOLATED_REAL_SEAL_OWNER_PAIR\\n");let x=');
s=once(s,'active="$state/r37a-active"','active="$state/r37b-owner-bridge-v2-active"');s=all(s,'R37A_ACTIVE','R37B_OWNER_BRIDGE_V2_ACTIVE',2);
s=once(s,'"$state/r37a-completed-$cid"','"$state/r37b-owner-bridge-v2-completed-$cid"');
s=once(s,'R22_R124_D4_R37A_SEAL_EXECUTION_XXXXXXXX.txt','R22_R124_D4_R37B_REAL_SEAL_OWNER_PAIR_R2_XXXXXXXX.txt');
s=once(s,'{ echo R124_D4_R37A_SEAL_EXECUTION;','{ echo R124_D4_R37B_REAL_SEAL_OWNER_PAIR_R2;');
s=once(s,'AWS_INSTANCE_IDENTITY|R37A_|R33_FROZEN_','AWS_INSTANCE_IDENTITY|R37A_|R37O_|R33_VERIFY_FAILED|R33_FROZEN_');
fs.writeFileSync(out,s,{flag:'wx',mode:0o700});console.log('R37O_DERIVED_RUNNER_SHA256='+sha(s));
