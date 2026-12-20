const fs=require('node:fs'),a=require('node:assert/strict'),c=require('node:crypto');
const [input,out]=process.argv.slice(2);let s=fs.readFileSync(input,'utf8');
a.equal(c.createHash('sha256').update(s).digest('hex'),'5d78c1b9ec4089b26a8138ad9e9ef33bc6e039b17717f993a6976f2f8030fe1d');
function once(x,y){a.equal(s.split(x).length,2);s=s.replace(x,()=>y);}
once('let targetSig=null,targetR9=null;','let targetSig=null,targetR9=null,targetOriginal=null;');
once('targetSig=original.observation_sha256;targetR9=o.observation_sha256;','targetSig=original.observation_sha256;targetR9=o.observation_sha256;targetOriginal=JSON.stringify(original.evidence);assert.equal(sha(targetOriginal),targetSig);');
once("console.log('R33_SOURCE_SEAL_VERIFIED=PASS');", "assert(targetOriginal);writeFileSync(dir+'/r37b-source-bytes.json',JSON.stringify({source:x.strict_bytes,original:targetOriginal,seal:JSON.stringify(observation)}),{flag:'wx',mode:0o600});console.log('R33_SOURCE_SEAL_VERIFIED=PASS');");
fs.writeFileSync(out,s,{flag:'wx',mode:0o600});
