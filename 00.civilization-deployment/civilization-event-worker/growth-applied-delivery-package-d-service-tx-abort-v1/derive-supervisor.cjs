'use strict';
const fs=require('fs'),a=require('assert/strict'),{createHash}=require('crypto');const sha=s=>createHash('sha256').update(s).digest('hex');function one(s,x,y){a.equal(s.split(x).length,2,x);return s.replace(x,()=>y)}
const file=process.argv[2];let s=fs.readFileSync(file,'utf8');a.equal(sha(s),'fc220afb699352c7b80da289f2a31322fd80e84d9b0e689b793c930a57e1965a');
s=one(s,'const minStart=393216,minRunning=98304;',`const minStart=393216,minRunning=98304;
// Never relay arbitrary worker stderr. Only bounded, secret-free failure labels.
const txDiagnostic=/^R37D_ROLE_TX_FAILURE=(issuer|dispatch|peer|relay)\\|(lock|check|readFence|readAttempt|authority\\.(?:read|readApproval|readInitialHistory|requirePin|session|active|actor|target)|ledger\\.(?:read|readDispatch|claim|record|claimDispatch)|reservation\\.(?:read|reservePrepared)|write)\\|(ROLLED_BACK|UNKNOWN)$/;
export function forwardRoleDiagnostics(stream,role,emit=console.log){let line='',discard=false,count=0;stream.on('data',chunk=>{for(const byte of chunk){if(byte===10){if(!discard&&count<20){const m=txDiagnostic.exec(line);if(m&&m[1]===role){emit(line);count++}}line='';discard=false;continue}if(discard)continue;if(byte<32||byte>126||line.length>=160){discard=true;line='';continue}line+=String.fromCharCode(byte)}});}`);
s=one(s,"children.set(k,child);child.stdin.end();child.stderr.resume();child.on('error'", "children.set(k,child);child.stdin.end();if(roleNames.includes(k))forwardRoleDiagnostics(child.stderr,k);else child.stderr.resume();child.on('error'");fs.writeFileSync(file,s);
