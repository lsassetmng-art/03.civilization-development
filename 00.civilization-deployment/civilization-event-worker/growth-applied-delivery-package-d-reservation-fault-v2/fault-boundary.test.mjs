import test from 'node:test';
import assert from 'node:assert/strict';
import {spawn,spawnSync} from 'node:child_process';
import {mkdtempSync,mkdirSync,chmodSync,chownSync,writeFileSync,readFileSync,existsSync,rmSync,cpSync,readdirSync} from 'node:fs';
import {join,dirname} from 'node:path';
import {fileURLToPath} from 'node:url';
import {setTimeout as delay} from 'node:timers/promises';
import {once} from 'node:events';
const base=dirname(fileURLToPath(import.meta.url)),stage=dirname(base),pkg='growth-applied-delivery-package-d-service-transport-v1';
const cases=[
 ['issue_success','issue','persona',{},null,'COMMITTED',1],
 ['admission_success','admission','civilization',{},null,'COMMITTED',1],
 ['persona_write_success','write','persona',{},null,'COMMITTED',1],
 ['civilization_write_success','write','civilization',{},null,'COMMITTED',1],
 ['peer_denied_before_commit','issue','persona',{peer:'check-denied'},null,'ROLLED_BACK',0],
 ['issuer_denied_before_commit','issue','persona',{issuer:'check-denied'},null,'ROLLED_BACK',0],
 ['peer_dies_before_commit','issue','persona',{peer:'check-kill'},null,'UNKNOWN',0],
 ['relay_dies_before_commit','write','civilization',{relay:'check-kill'},null,'UNKNOWN',0],
 ['persona_commit_request_loss','write','persona',{dispatch:'request-loss'},null,'UNKNOWN',0],
 ['civilization_commit_request_loss','write','civilization',{relay:'request-loss'},null,'UNKNOWN',0],
 ['persona_commit_response_loss','write','persona',{dispatch:'response-loss'},null,'UNKNOWN',1],
 ['civilization_commit_response_loss','write','civilization',{relay:'response-loss'},null,'UNKNOWN',1],
 ['commit_rollback_tag','issue','persona',{issuer:'commit-rollback'},null,'ROLLED_BACK',0],
 ['issue_peer_loss_after_check','issue','persona',{},'peer','UNKNOWN',1],
 ['persona_peer_loss_after_check','write','persona',{},'peer','COMMITTED',1],
 ['civilization_dispatch_loss_after_check','write','civilization',{},'dispatch','COMMITTED',1],
];
const uid={issuer:31401,dispatch:31402,peer:31403,relay:31404},coord=31405,env={PATH:'/usr/bin:/bin',LC_ALL:'C'};
const settled=c=>c.exitCode!==null||c.signalCode!==null;
async function waitFor(fn,ms=6000){const end=Date.now()+ms;while(!fn()){if(Date.now()>end)throw Error('TEST_TIMEOUT');await delay(10)}}
function launch(id,groups,entry,mode,data){return spawn('setpriv',['--reuid',String(id),'--regid',String(id),...(groups.length?['--groups',groups.join(',')]:['--clear-groups']),'--no-new-privs',process.execPath,entry,mode,JSON.stringify(data)],{env,stdio:['ignore','pipe','pipe']})}
async function stop(c,signal='SIGTERM'){if(!settled(c)){const exit=once(c,'exit');c.kill(signal);await Promise.race([exit,delay(1000)]);if(!settled(c)){c.kill('SIGKILL');await exit}}}
test('R3 real Unix socket / separate UID fault-boundary characterization', {timeout:120000},async t=>{
 assert.equal(process.getuid(),0);for(const id of [...Object.values(uid),coord]){for(const table of ['passwd','group'])assert.equal(spawnSync('getent',[table,String(id)]).status,2);for(const x of readdirSync('/proc').filter(x=>/^\d+$/.test(x))){let p;try{p=readFileSync('/proc/'+x+'/status','utf8')}catch(e){if(['ENOENT','ESRCH'].includes(e.code))continue;throw e}assert(!p.match(/^(?:Uid|Gid|Groups):[^\n]*/gm)?.some(row=>row.split(/\s+/).slice(1).map(Number).includes(id)),'UID_IN_USE')}}
 const root=mkdtempSync('/tmp/r37d-fault-');chmodSync(root,0o755);
 try{
 const code=join(root,'code');cpSync(stage,code,{recursive:true});const entry=join(code,pkg,'role-fault-fixture.mjs');
 for(const [name,kind,destination,faults,kill,expected,commits] of cases)await t.test(name,{timeout:15000},async()=>{
  const dir=join(root,name);mkdirSync(dir,{mode:0o755});const workers={},endpoints={},events={},children=[];const a=kind==='issue'?'issuer':'dispatch',b=kind==='write'&&destination==='civilization'?'relay':'peer',target=kind==='write'&&destination==='civilization'?b:a;
  try{
   for(const k of [a,b]){const d=join(dir,k);mkdirSync(d,{mode:0o755});const s=join(d,'socket');mkdirSync(s,{mode:0o750});chownSync(s,uid[k],uid[k]);events[k]=join(d,'events');writeFileSync(events[k],'',{mode:0o600});chownSync(events[k],uid[k],uid[k]);endpoints[k]={uid:uid[k],gid:uid[k],path:join(s,'s')};
    const c=launch(uid[k],[],entry,'worker',{role:k,endpoint:endpoints[k],events:events[k],fault:faults[k]??null});children.push(c);workers[k]=c;let out='',err='';c.stdout.on('data',x=>out+=x);c.stderr.on('data',x=>err+=x);await waitFor(()=>out.includes('READY')||settled(c));assert(out.includes('READY'),err);
   }
   const control=join(dir,'control');mkdirSync(control,{mode:0o700});chownSync(control,coord,coord);const ready=join(control,'ready'),go=join(control,'go');
   const client=launch(coord,[uid[a],uid[b]],entry,'coordinator',{kind,destination,endpoints,barrierRole:kill?b:null,ready,go});children.push(client);let output='',err='';client.stdout.on('data',x=>output+=x);client.stderr.on('data',x=>err+=x);
   if(kill){await waitFor(()=>existsSync(ready)||settled(client));assert.equal(readFileSync(ready,'utf8'),'CHECK_ACK\n');assert(!settled(workers[kill]));await stop(workers[kill],'SIGKILL');assert.equal(workers[kill].signalCode,'SIGKILL');writeFileSync(go,'GO\n',{flag:'wx'});}
   await waitFor(()=>settled(client));assert.equal(client.exitCode,0,err);const r=JSON.parse(output);assert.equal(r.status,expected);assert.equal(r.value,expected==='COMMITTED'?42:null);
   const lines=k=>readFileSync(events[k],'utf8').trim().split('\n');const count=(k,m)=>lines(k).filter(x=>x===m).length;
   assert.equal(count(target,'COMMIT'),commits);assert.equal(count(target===a?b:a,'COMMIT'),0);assert(count(target,'COMMIT_REQUEST')<=1);assert.equal(count(target===a?b:a,'COMMIT_REQUEST'),0);
   if(name.includes('before_commit'))assert.equal(count(target,'COMMIT_REQUEST'),0);
   if(name.includes('request_loss')||name.includes('response_loss'))assert.equal(count(target,'COMMIT_REQUEST'),1);
   if(kill)assert.equal(count(kill,'CHECK'),1);
   console.log('OBSERVED|'+name+'|'+r.status+'|synthetic_commit_count='+commits);
  }finally{for(const c of children.reverse())await stop(c);}
 });
 }finally{rmSync(root,{recursive:true,force:true})}
});
