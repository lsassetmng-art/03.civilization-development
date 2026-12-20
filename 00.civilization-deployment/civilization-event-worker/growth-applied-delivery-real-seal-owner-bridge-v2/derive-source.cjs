const fs=require('node:fs'),a=require('node:assert/strict'),c=require('node:crypto');
const [input,out]=process.argv.slice(2);let s=fs.readFileSync(input,'utf8');
a.equal(c.createHash('sha256').update(s).digest('hex'),'5d78c1b9ec4089b26a8138ad9e9ef33bc6e039b17717f993a6976f2f8030fe1d');
function once(x,y){a.equal(s.split(x).length,2);s=s.replace(x,()=>y);}
once("import {verifyOriginalSignature} from './original-signature.mjs';", "import {verifyOriginalSignature} from './original-signature.mjs';\nimport {canonicalize} from './event-signature.mjs';\nimport {exactOriginalObservationBytes} from './r37b-owner-bridge/original-observation-bytes.mjs';");
once("process.on('uncaughtException',e=>{console.error('R33_VERIFY_FAILED='+(/^R33_[A-Z_]+$/.test(e.message)?e.message:e.name));process.exit(1)});", "process.on('uncaughtException',e=>{console.error('R33_VERIFY_FAILED='+(/^(R33|R37O)_[A-Z_]+$/.test(e.message)?e.message:e.name));const loc=/verify-producer-seal-r37b\\.mjs:(\\d+):(\\d+)/.exec(String(e.stack));if(loc)console.error('R37O_SOURCE_ERROR_LOCATION='+loc[1]+':'+loc[2]);process.exit(1)});");
once('let targetSig=null,targetR9=null;','let targetSig=null,targetR9=null,targetOriginal=null;');
once('targetSig=original.observation_sha256;targetR9=o.observation_sha256;','targetSig=original.observation_sha256;targetR9=o.observation_sha256;targetOriginal=exactOriginalObservationBytes(original,canonicalize);');
once("console.log('R33_SOURCE_SEAL_VERIFIED=PASS');", "assert(targetOriginal);console.log('R37O_ORIGINAL_CANONICAL_BYTES=PASS');writeFileSync(dir+'/r37b-source-bytes.json',JSON.stringify({source:x.strict_bytes,original:targetOriginal,seal:JSON.stringify(observation)}),{flag:'wx',mode:0o600});console.log('R33_SOURCE_SEAL_VERIFIED=PASS');");
fs.writeFileSync(out,s,{flag:'wx',mode:0o600});
