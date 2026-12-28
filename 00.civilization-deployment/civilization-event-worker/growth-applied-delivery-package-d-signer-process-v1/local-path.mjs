// Paths beneath a trusted supervisor-owned ancestor. Root-sticky /tmp is accepted for tests.
import {lstatSync} from 'node:fs';
import {dirname,isAbsolute,normalize} from 'node:path';
const need=x=>{if(!x)throw Error('R37D_SIGNER_PATH_DENIED')};
export function protectedParent(path,uid,gid,mode){
 need(typeof path==='string'&&isAbsolute(path)&&normalize(path)===path&&path!=='/'&&Number.isInteger(uid)&&uid>0&&Number.isInteger(gid)&&gid>0);
 const parent=dirname(path),d=lstatSync(parent);need(d.isDirectory()&&!d.isSymbolicLink()&&d.uid===uid&&d.gid===gid&&(d.mode&0o7777)===mode);
 for(let p=dirname(parent);;p=dirname(p)){const s=lstatSync(p);need(s.isDirectory()&&!s.isSymbolicLink()&&s.uid===0&&((s.mode&0o022)===0||(s.mode&0o1000)!==0));if(p==='/')break;}
}
export function safeEnvironment(env=process.env){return !Object.keys(env).some(k=>/^PG/i.test(k)||/^(NODE_OPTIONS|NODE_PATH|NODE_TLS_REJECT_UNAUTHORIZED|LD_PRELOAD|LD_LIBRARY_PATH|LD_AUDIT)$/.test(k))}
