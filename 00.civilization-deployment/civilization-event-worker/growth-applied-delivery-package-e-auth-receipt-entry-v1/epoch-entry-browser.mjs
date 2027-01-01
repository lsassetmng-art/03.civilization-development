// This client owns only the two-phase public entry protocol. It cannot inspect HttpOnly cookies.
const prefix='/api/civilization/auth/epoch/',modeHeader='x-civilization-epoch-mode-v2';
const state=status=>Object.freeze({status});
export function createEpochEntryBrowser({fetcher=globalThis.fetch?.bind(globalThis)}={}){
 if(typeof fetcher!=='function')throw Error('AUTH_CLIENT_CONFIGURATION');let busy=false;
 async function call(path,mode){const r=await fetcher(prefix+path,{method:'POST',credentials:'same-origin',cache:'no-store',redirect:'error',headers:{Accept:'application/json',[modeHeader]:mode}});if(r.redirected||r.status!==200||!/^application\/json(?:\s*;|$)/i.test(r.headers.get('content-type')||'')||!r.body)throw Error('ENTRY_HOLD');const reader=r.body.getReader(),decoder=new TextDecoder('utf-8',{fatal:true});let size=0,s='';try{for(;;){const {done,value}=await reader.read();if(done)break;size+=value.byteLength;if(size>1024)throw Error('ENTRY_HOLD');s+=decoder.decode(value,{stream:true})}s+=decoder.decode()}finally{await reader.cancel().catch(()=>{})}const v=JSON.parse(s);if(!v||Object.keys(v).length!==2||v.ok!==true||typeof v.code!=='string')throw Error('ENTRY_HOLD');return v.code}
 async function run(mode){if(busy)return state('busy');busy=true;try{if(mode!=='replace_ready'){const c=await call('challenge',mode);if(c==='AUTH_ENTRY_PRESENT'&&mode==='first')return state('present');if(c!=='AUTH_ENTRY_CHALLENGE')return state('unknown')}return state(await call('bootstrap',mode)==='AUTH_ENTRY_READY'?'ready':'unknown')}catch{return state('unknown')}finally{busy=false}}
 return Object.freeze({prepareFirst:()=>run('first'),rotate:()=>run('rotate'),recoverUnused:()=>run('replace_ready')});
}
