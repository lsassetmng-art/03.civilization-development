// Browser transport; a submit is one request only. No redirects, retry, storage or authority inference.
import {paths,uuid,digest,readPreview,readResult} from './wire.mjs';
export function createStageClient(fetcher=globalThis.fetch.bind(globalThis)){
 const send=async(path,body)=>{const r=await fetcher(path,{method:'POST',credentials:'same-origin',mode:'same-origin',redirect:'error',cache:'no-store',headers:{'content-type':'application/json','x-r37-intent':'stage-v1'},body:JSON.stringify(body)});if(!r.ok)return null;return r.json();};
 let submitted=false;
 return Object.freeze({async preview(id){if(submitted||!uuid(id))return null;try{return readPreview(await send(paths.preview,{operation_id:id}),id);}catch{return null;}},async submit(preview){if(submitted||!uuid(preview?.operation_id)||!digest(preview?.preview_sha256))return null;submitted=true;try{return readResult(await send(paths.submit,{operation_id:preview.operation_id,preview_sha256:preview.preview_sha256}));}catch{return null;}}});
}
