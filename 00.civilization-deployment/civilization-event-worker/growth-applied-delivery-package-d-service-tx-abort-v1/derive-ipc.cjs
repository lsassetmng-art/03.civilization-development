'use strict';
const fs=require('fs'),a=require('assert/strict'),c=require('crypto');const sha=s=>c.createHash('sha256').update(s).digest('hex');
function one(s,x,y){a.equal(s.split(x).length,2,'anchor: '+x.slice(0,90));return s.replace(x,()=>y)}
function ipc(s){a.equal(sha(s),'4a1d4ba15424ee7a273732a4477e7ad74175030f93f153aca4f0be77c3d3ec89');
s=one(s,'closed=false,finished=false;const timer','closed=false,finished=false,aborted=false;const timer');
s=one(s,"let result=null;if(seq===1){need(v.method==='begin'&&v.args.length===1&&v.args[0]===role);tx=await open();need(tx&&typeof tx==='object')}else{need(tx&&Object.hasOwn(map[role],v.method)&&v.args.length===map[role][v.method]);if(v.method==='finish'){need(!finished&&['COMMIT','ROLLBACK'].includes(v.args[0]));finished=true}if(finished)need(['finish','close','rollback'].includes(v.method));if(v.method==='close'){await tx.close?.();tx=null}else result=(await callTarget(tx,v.method,v.args))??null}",`let result=null;if(seq===1){need(v.method==='begin'&&v.args.length===1&&v.args[0]===role);tx=await open();need(tx&&typeof tx==='object')}else{
     need(Object.hasOwn(map[role],v.method)&&v.args.length===map[role][v.method]);
     if(aborted){need(['rollback','close'].includes(v.method));}
     else{need(tx);if(v.method==='finish'){need(!finished&&['COMMIT','ROLLBACK'].includes(v.args[0]));finished=true}if(finished)need(['finish','close','rollback'].includes(v.method));if(v.method==='close'){await tx.close?.();tx=null}else{
      try{result=(await callTarget(tx,v.method,v.args))??null}catch(err){
       // No COMMIT or cleanup failure may be converted into a confirmed abort.
       if(finished||['finish','rollback','close'].includes(v.method)||typeof tx.finish!=='function')throw err;
       finished=true;try{need(await tx.finish('ROLLBACK')==='ROLLBACK');await tx.close();tx=null;aborted=true;}catch{console.error('R37D_ROLE_TX_FAILURE='+role+'|'+v.method+'|UNKNOWN');throw err;}
       console.error('R37D_ROLE_TX_FAILURE='+role+'|'+v.method+'|ROLLED_BACK');
       if(!closed&&!s.destroyed)s.write(wire({id:seq,error:'ROLLED_BACK'}));return;
      }
     }}
    }`);
s=one(s,"frames(s,v=>{try{need(pending&&plain(v)&&Object.keys(v).join(',')==='id,value'&&v.id===seq);const p=pending;pending=null;p.resolve(v.value)}catch{s.destroy();fail()}});",`frames(s,v=>{try{need(pending&&plain(v)&&v.id===seq);const shape=Object.keys(v).join(',');need(shape==='id,value'||(shape==='id,error'&&v.error==='ROLLED_BACK'));const p=pending;pending=null;if(shape==='id,error')p.reject(Error('R37D_ROLE_CONFIRMED_ROLLBACK'));else p.resolve(v.value)}catch{s.destroy();fail()}});`);
return s;}
module.exports={ipc,one,sha};if(require.main===module){let f=process.argv[2];fs.writeFileSync(f,ipc(fs.readFileSync(f,'utf8')))}
