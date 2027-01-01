import fs from 'node:fs';import assert from 'node:assert/strict';import {createHash} from 'node:crypto';
const sql=fs.readFileSync(new URL('auth-public-entry.sql',import.meta.url),'utf8'),port=fs.readFileSync(new URL('entry-admission-pg.mjs',import.meta.url),'utf8');const body=sql.split('AS $f$')[1]?.split('$f$;')[0];assert.ok(body&&sql.match(/CREATE FUNCTION /g)?.length===1&&sql.match(/\$f\$/g)?.length===2&&sql.match(/^COMMIT;$/gm)?.length===1&&sql.endsWith('COMMIT;\n'));assert.ok(port.includes(createHash('md5').update(body).digest('hex')));assert.ok(body.includes("VALUES(b,'global','',1)")&&body.includes('civilization_auth_coord.proof_v1'));assert.ok(!/ALTER TABLE|DROP |TRUNCATE|CREATE TABLE/i.test(sql));console.log('PUBLIC_ENTRY_SQL_STATIC=PASS_NOT_EXECUTED');
// Fixed Git blobs from the saved parent, verified through the repository connector.
for(const [rel,expected] of [
 ['../growth-applied-delivery-package-e-auth-coordination-v1/coordination-pg.mjs','d06a56b8f9c734a8c702484789d745db44853a1e'],
 ['../growth-applied-delivery-package-e-auth-coordination-v1/gateway-proof.mjs','ce0e737dd922523855d8c03c3883cf95efe5d625'],
 ['../growth-applied-delivery-package-e-auth-coordination-v1/ingress-admission.mjs','5bd9e10a0e5265f2207564be08384302f5036c56'],
 ['../growth-applied-delivery-package-e-auth-epoch-authority-v1/epoch-authority-pg.mjs','4aaea2e62ce01e5def396cdc483df218e9a38e1a'],
 ['../growth-applied-delivery-package-e-auth-epoch-authority-v1/epoch-cookie-owner.mjs','2cf1b3c39a02e4daeeeb5bbe56142c9bacd477b1'],
 ['../growth-applied-delivery-package-e-auth-owner-http-v1/browser-epoch.mjs','704b7d2369d2abcd8b18d76f62564619e1169902']]){const bytes=fs.readFileSync(new URL(rel,import.meta.url));assert.equal(createHash('sha1').update('blob '+bytes.length+'\0').update(bytes).digest('hex'),expected)}console.log('PUBLIC_ENTRY_GIT_BLOB_PINS=PASS_6');
