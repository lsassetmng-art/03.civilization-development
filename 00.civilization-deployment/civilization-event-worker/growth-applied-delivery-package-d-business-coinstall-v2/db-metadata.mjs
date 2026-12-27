import {readFileSync} from 'node:fs';
import {resolve} from 'node:path';
import {pathToFileURL} from 'node:url';
const fields=['name','owner','encoding','locale_provider','is_template','allow_connections','connection_limit','collate','ctype','locale','collation_version','acl','raw_acl_is_null'];
const bad=(field)=>{throw Error('R37D_DB_METADATA_INVALID:'+field)};
function checked(v){
 if(!v||typeof v!=='object'||Array.isArray(v)||Object.keys(v).sort().join('|')!==[...fields].sort().join('|'))bad('shape');
 for(const k of ['name','owner','locale_provider','collate','ctype'])if(typeof v[k]!=='string'||!v[k])bad(k);
 for(const k of ['locale','collation_version'])if(v[k]!==null&&typeof v[k]!=='string')bad(k);
 for(const k of ['encoding','connection_limit'])if(!Number.isSafeInteger(v[k]))bad(k);
 for(const k of ['is_template','allow_connections','raw_acl_is_null'])if(typeof v[k]!=='boolean')bad(k);
 if(!Array.isArray(v.acl))bad('acl');
 const entries=v.acl.map(x=>{
  if(!Array.isArray(x)||x.length!==4||!(x[0]===null||(typeof x[0]==='string'&&x[0]))||typeof x[1]!=='string'||!x[1]||!['CONNECT','CREATE','TEMPORARY'].includes(x[2])||typeof x[3]!=='boolean')bad('acl_entry');
  return JSON.stringify(x);
 }).sort();
 if(new Set(entries).size!==entries.length)bad('acl_duplicate');
 return {...v,acl:entries};
}
export function compareMetadata(a,b){
 const x=checked(a),y=checked(b);
 const mismatch=fields.filter(k=>k!=='raw_acl_is_null'&&JSON.stringify(x[k])!==JSON.stringify(y[k]));
 if(mismatch.length)throw Error('R37D_DB_METADATA_MISMATCH:'+mismatch.join(','));
 return {rawAclNullRepresentationChanged:x.raw_acl_is_null!==y.raw_acl_is_null};
}
if(process.argv[1]&&import.meta.url===pathToFileURL(resolve(process.argv[1])).href){
 try{if(process.argv.length!==4)bad('arguments');const r=compareMetadata(...process.argv.slice(2).map(f=>JSON.parse(readFileSync(f,'utf8'))));console.log('R37D_BUSINESS_DB_ACL_NULL_REPRESENTATION_CHANGED='+String(r.rawAclNullRepresentationChanged));console.log('R37D_BUSINESS_DB_METADATA_EXACT=PASS');}
 catch(e){const m=String(e.message);console.error(/^R37D_DB_METADATA_(INVALID|MISMATCH):[a-z_,]+$/.test(m)?m:'R37D_DB_METADATA_READ_OR_PARSE_FAILED');process.exitCode=2;}
}
