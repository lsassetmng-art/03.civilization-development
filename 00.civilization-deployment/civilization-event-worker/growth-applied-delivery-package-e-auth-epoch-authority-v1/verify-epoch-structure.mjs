import fs from 'node:fs';
import assert from 'node:assert/strict';
import {createHash} from 'node:crypto';
// Lexical scope check, not a substitute for the PostgreSQL parser.
// Recognize dollar bodies, quoted literals/identifiers and line comments before splitting.
export function statements(sql){
 const out=[];let cur='',i=0;
 while(i<sql.length){
  const c=sql[i];
  if(sql.startsWith('--',i)){const e=sql.indexOf('\n',i);i=e<0?sql.length:e;cur+=' ';continue}
  if(sql.startsWith('/*',i))throw Error('unexpected block comment');
  const dollar=c==='$'&&sql.slice(i).match(/^\$(?:[A-Za-z_][A-Za-z_0-9]*)?\$/);
  if(dollar){const d=dollar[0],e=sql.indexOf(d,i+d.length);assert.ok(e>=0,'unclosed dollar body');cur+=sql.slice(i,e+d.length);i=e+d.length;continue}
  if(c==="'"||c==='"'){let j=i+1,closed=false;while(j<sql.length){if(sql[j]===c){if(sql[j+1]===c){j+=2;continue}j++;closed=true;break}j++}assert.ok(closed,'unclosed quote');cur+=sql.slice(i,j);i=j;continue}
  if(c===';'){assert.ok(cur.trim(),'empty statement');out.push(cur.trim());cur='';i++;continue}
  cur+=c;i++;
 }
 assert.equal(cur.trim(),'','trailing incomplete statement');return out;
}
const order=[/^BEGIN$/, /^SET LOCAL search_path=/,/^SET LOCAL lock_timeout=/,/^SET LOCAL statement_timeout=/,/^DO \$gate\$/, /^CREATE TABLE civilization_auth_coord\.epoch_approval_v1\(/,/^CREATE UNIQUE INDEX epoch_one_successor_v1 /,/^ALTER TABLE civilization_auth_coord\.epoch_approval_v1 ENABLE /,/^ALTER TABLE civilization_auth_coord\.epoch_approval_v1 FORCE /,/^CREATE POLICY owner_only /,/^CREATE FUNCTION civilization_auth_coord\.approve_epoch_v1\(/,/^CREATE FUNCTION civilization_auth_coord\.inspect_epoch_v1\(/,/^CREATE FUNCTION civilization_auth_coord\.consume_epoch_v1\(/,/^REVOKE ALL ON civilization_auth_coord\.epoch_approval_v1 /,/^REVOKE ALL ON FUNCTION /,/^GRANT USAGE ON SCHEMA /,/^GRANT EXECUTE ON FUNCTION civilization_auth_coord\.approve_epoch_v1\(/,/^GRANT EXECUTE ON FUNCTION civilization_auth_coord\.consume_epoch_v1\(/,/^REVOKE EXECUTE ON FUNCTION civilization_auth_coord\.open_v1\(/,/^COMMIT$/];
export function verifyStructure(sql){const ss=statements(sql);assert.equal(ss.length,order.length,'statement count');ss.forEach((s,i)=>assert.match(s,order[i],`statement ${i+1}`));for(const s of ss.slice(10,13)){const m=s.match(/ AS \$f\$([\s\S]*?)\$f\$$/);assert.ok(m,'function delimiter');assert.match(m[1],/^\nDECLARE [^\n]+;\nBEGIN\n/);assert.match(m[1],/\nEND $/);assert.equal((m[1].match(/\bDECLARE\b/g)||[]).length,1);assert.doesNotMatch(m[1],/\b(?:CREATE FUNCTION|COMMIT|GRANT EXECUTE|REVOKE EXECUTE)\b/i)}const inspect=ss[11];assert.ok(inspect.includes("!~ '^[0-9a-f]{64}$' THEN RETURN NULL; END IF;"));assert.ok(inspect.includes('WHERE evidence_hash=p_evidence;'));assert.equal((sql.match(/CREATE FUNCTION civilization_auth_coord\./g)||[]).length,3);return true}
export function verifyCanonical(sql){verifyStructure(sql);assert.equal(createHash('sha256').update(sql).digest('hex'), '5cb3a46b94f894c4996449c3904aa71eb0674ad726fe41afafe1333abc556d93');return true}
if(process.argv[1]&&import.meta.url===new URL('file://'+process.argv[1]).href){verifyCanonical(fs.readFileSync(new URL('auth-epoch-authority.sql',import.meta.url),'utf8'));console.log('EPOCH_SQL_STRUCTURE_AND_CANONICAL=PASS_NOT_EXECUTED')}
