import {readFileSync,writeFileSync} from 'node:fs';
import {createHash} from 'node:crypto';
const here=new URL('./',import.meta.url),src=readFileSync(new URL('../growth-applied-delivery-package-c-dedicated-transport-v1/transport.mjs',here),'utf8');
const need=x=>{if(!x)throw Error('R37D_SOURCE_DRIFT')};
need(createHash('sha256').update(src).digest('hex')==='5e4b7875646a76fe76f88545ead0b2caf3d8f73bab284d5c2f2aaf18562089b9');
function replace(s,a,b){need(s.split(a).length===2);return s.replace(a,b)}
let db=src.slice(0,src.indexOf('// Only trusted composition gets these functions.'));
need(db.length>1000);db=replace(db,"import {types,isDeepStrictEqual} from 'node:util';","import {types,isDeepStrictEqual} from 'node:util';\nimport {createHash} from 'node:crypto';");
db=replace(db,'async function begin(kind,cfg,Client){',"export async function openRoleTransaction(kind,input,Client){\n need(Object.hasOwn(roles,kind)&&typeof Client==='function');const cfg=config(input);");
db=replace(db,"reserve:command=>{const p=prepareReservation(command,command.proof.owner);return call('reserve',['text','jsonb'],[p.raw,j(p.request)])}","reservePrepared:(raw,req)=>{const q=reservationRequest(req);need(typeof raw==='string'&&Buffer.byteLength(raw)<=33554432&&createHash('sha256').update('r37c-global-reservation-command-v1\\0').update(raw).digest('hex')===q.command_sha256);return call('reserve',['text','jsonb'],[raw,j(q)])}");
const start=src.indexOf(' const run=mode=>async(destination,work)=>'),end=src.lastIndexOf('\n}');need(start>0&&end>start);let orchestration=src.slice(start,end);
orchestration=replace(orchestration,"begin(mode==='issue'?'issuer':'dispatch',cfg[mode==='issue'?'issuer':'dispatch'],Client)","openRole(mode==='issue'?'issuer':'dispatch')");orchestration=replace(orchestration,'begin(ck,cfg[ck],Client)','openRole(ck)');
const coord="// Generated from pinned transport; transaction/commit/cleanup order unchanged.\nimport {isDeepStrictEqual} from 'node:util';\nconst need=x=>{if(!x)throw Error('R37D_REMOTE_TRANSPORT_DENIED')};\nconst outcome=(status,value=null)=>Object.freeze({status,value});\nexport function composeRoleTransport(openRole){need(typeof openRole==='function');\n"+orchestration+'\n}\n';
for(const [name,content] of [['role-db.mjs',db],['coordinator.mjs',coord]]){const f=new URL(name,here);if(process.argv.includes('--check'))need(readFileSync(f,'utf8')===content);else writeFileSync(f,content)}
