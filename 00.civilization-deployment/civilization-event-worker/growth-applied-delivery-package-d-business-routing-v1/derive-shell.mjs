// Derive isolated C test shells, keeping every assertion and SQL install unchanged.
import {readFileSync,writeFileSync} from 'node:fs';import {createHash} from 'node:crypto';import {join} from 'node:path';
const pins={'run-live-fixture.sh':'219a240b06c7de35eccd66a324f864eaef9159505eed8a2a61aed852373c46f7','run-live-recovery.sh':'e1f0a5494f70ed779f22294a1b296149e3793006c1f35888048069762dd61cca'};
function rep(s,a,b,n=1){if(s.split(a).length-1!==n)throw Error('R37D_SHELL_DRIFT');return s.split(a).join(b)}
const cluster='growth-applied-delivery-package-d-business-routing-v1';
export function deriveShell(name,s){if(!Object.hasOwn(pins,name)||createHash('sha256').update(s).digest('hex')!==pins[name])throw Error('R37D_SHELL_PIN_DENIED');
 s=rep(s,'r37c_registry_fixture|$work/db|170011|true','r37c_registry_fixture|$work/d-business/persona/db|170011|true');s=rep(s,'growth-applied-delivery-package-c-live-auth-integration-v3',cluster);
 s=rep(s,'"$work" "$port"','"$work" "$d_persona_port" "$d_civilization_port"',name==='run-live-fixture.sh'?1:2);
 if(name==='run-live-fixture.sh'){
  for(const tag of ['C_HBA','C_DEDICATED_HBA','C_LIVE_HBA','RECOVERY_HBA']){const re=new RegExp('cat >> "\\$work/db/pg_hba.conf" <<\''+tag+'\'\\n([\\s\\S]*?)\\n'+tag+'\\npg_ctl -D "\\$work/db" reload >/dev/null');const m=s.match(re);if(!m)throw Error('R37D_HBA_DRIFT');const lines=m[1].split('\n');if(lines.some(l=>!/^hostssl (r37c_registry_fixture|r37c_a_civ_fixture) [a-z0-9_,]+ 127\.0\.0\.1\/32 scram-sha-256$/.test(l)))throw Error('R37D_HBA_SCOPE');let b='';for(const l of lines){const side=l.includes(' r37c_registry_fixture ')?'persona':'civilization';b+=`printf '%s\\n' '${l}' >> "$work/d-business/${side}/db/pg_hba.conf"\n`;}b+='d_reload_both';s=rep(s,m[0],b);}
  s=rep(s,'"$k" "$pw" "$cap" "$k" | reg >/dev/null; unset pw','"$k" "$pw" "$cap" "$k" | d_dedicated_db "$k" >/dev/null; unset pw');
  s=rep(s,'"$k" "$pw" "$role" "$k" | reg >/dev/null; unset pw','"$k" "$pw" "$role" "$k" | d_live_db "$k" >/dev/null; unset pw');
  s=rep(s,'"$login" "$pw" "$cap" "$login" | reg >/dev/null','"$login" "$pw" "$cap" "$login" | d_side_db "$side" >/dev/null');
  s=rep(s,'do reg -c "DROP ROLE r37c_c_live_$k;"','do d_live_db "$k" -c "DROP ROLE r37c_c_live_$k;"');
  s=rep(s,'do reg -c "DROP ROLE r37c_c_test_$k;"','do d_dedicated_db "$k" -c "DROP ROLE r37c_c_test_$k;"');
  const old1='[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname LIKE \'r37c_c_live_%\')") == t ]]';s=rep(s,old1,old1+'\n'+old1.replace('$(reg ','$(a_civ '));
  const old2='[[ $(reg -At -c "SELECT NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname IN(\'r37c_c_test_issuer\',\'r37c_c_test_dispatch\',\'r37c_c_test_peer\',\'r37c_c_test_relay\'))") == t ]]';s=rep(s,old2,old2+'\n'+old2.replace('$(reg ','$(a_civ '));
 }else{
 s=rep(s,"reg -c 'REVOKE r37c_c_persona_recovery_reader_v1 FROM r37c_c_fixture_p_read; REVOKE r37c_c_civ_recovery_reader_v1 FROM r37c_c_fixture_c_read; DROP ROLE r37c_c_fixture_p_read,r37c_c_fixture_c_read;' >/dev/null","reg -c 'REVOKE r37c_c_persona_recovery_reader_v1 FROM r37c_c_fixture_p_read; DROP ROLE r37c_c_fixture_p_read;' >/dev/null\na_civ -c 'REVOKE r37c_c_civ_recovery_reader_v1 FROM r37c_c_fixture_c_read; DROP ROLE r37c_c_fixture_c_read;' >/dev/null");const old='[[ $(reg -At -c "SELECT to_regrole(\'r37c_c_fixture_p_read\') IS NULL AND to_regrole(\'r37c_c_fixture_c_read\') IS NULL") == t ]]';s=rep(s,old,old+'\n'+old.replace('$(reg ','$(a_civ '));
 }
 s=rep(s,'pg_ctl -D "$work/db" -m fast -w stop\npg_ctl -D "$work/db" -l "$work/registry-server.log" -w start','d_restart_independent');if(s.includes('$work/db')||s.includes('"$port"'))throw Error('R37D_COMMON_CLUSTER_REFERENCE');return s;
}
if(process.argv.length===4){for(const name of Object.keys(pins))writeFileSync(join(process.argv[3],name),deriveShell(name,readFileSync(join(process.argv[2],name),'utf8')),{flag:'wx',mode:0o600});console.log('R37D_DERIVED_SHELLS=PASS_2')}
