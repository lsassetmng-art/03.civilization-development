import assert from 'node:assert/strict';
import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
const src=readFileSync(new URL('../growth-applied-delivery-package-b-coinstall-v2/fixture-signatures.mjs',import.meta.url),'utf8');assert.equal(createHash('sha256').update(src).digest('hex'),'53a8da5a10a7bcbe74b717688a2681ff795200c12b81ddbf7dd66aa61f16f2e8');
const one=(s,a,b)=>{assert.equal(s.split(a).length,2);return s.replace(a,()=>b)};
let out=one(src,'function enroll(role){const key=pair()',`function enroll(role,target=null){if(target!==null){assert.equal(role,'appointment_admin');assert.deepEqual(Object.keys(target).sort(),['binding_id','civilization_id','persona_user_id']);assert(/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(target.binding_id)&&/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(target.persona_user_id)&&/^fixture-[a-f0-9-]{36}$/.test(target.civilization_id))}const key=pair()`);
out=one(out,'role_code:role,...person(),valid_from_epoch','role_code:role,...(target??person()),valid_from_epoch');
const file=new URL('fixture-signatures.mjs',import.meta.url);if(process.argv.includes('--check'))assert.equal(readFileSync(file,'utf8'),out);else writeFileSync(file,out);
