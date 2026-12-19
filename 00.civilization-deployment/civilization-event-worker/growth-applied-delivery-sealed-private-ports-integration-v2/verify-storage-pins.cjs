// Fail closed on any inconsistency between fixed SQL sources and private writer body pins.
const fs=require('node:fs'),p=require('node:path'),a=require('node:assert/strict'),c=require('node:crypto');
const [source36,storage,ports,payload]=process.argv.slice(2);
const read=(dir,f)=>fs.readFileSync(p.join(dir,f),'utf8');
const original=read(ports,'sealed-write.sql'),corrected=read(payload,'sealed-write-r2.sql');
const body=(sql,name)=>{const m=[...sql.matchAll(new RegExp('CREATE (?:OR REPLACE )?FUNCTION [^\\n]*\\b'+name+'\\([^\\n]*?AS (\\$[a-zA-Z_0-9]*\\$)([\\s\\S]*?)\\1','g'))];a.equal(m.length,1,name);return m[0][2]};
const pairs=[[fs.readFileSync(source36,'utf8'),'decode_signed_body_v1'],...['sealed_observation_link_digest_v2','prepare_review_row_v2','prepare_approval_row_v2'].map(n=>[read(storage,'sealed-storage-migration.sql'),n]),[read(ports,'persona-sealed-authority.sql'),'private_sealed_authority_v1']];
const bad='29b011334a4963475e60b8d29a6c61b225',good='29b011334a4963475e60b8d29a6db225';a.equal(original.split(bad).length,2);a.equal(corrected,original.replace(bad,good));
for(const [sql,name] of pairs){const hash=c.createHash('md5').update(body(sql,name)).digest('hex');const lines=corrected.split('\n').filter(l=>l.includes("."+name+"(")&&l.includes('md5('));a.equal(lines.length,1,name);a(lines[0].includes("='"+hash+"'"),name);console.log('R37P_SOURCE_BODY_MD5=PASS:'+name+':'+hash)}
console.log('R37P_SOURCE_BODY_PINS=PASS_5');
