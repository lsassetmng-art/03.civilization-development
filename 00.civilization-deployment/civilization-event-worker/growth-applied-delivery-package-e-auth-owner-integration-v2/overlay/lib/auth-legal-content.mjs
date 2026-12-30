import fs from 'node:fs/promises';
import { constants } from 'node:fs';
import path from 'node:path';
import { createHash } from 'node:crypto';

const MAX_DOCUMENT_BYTES=128*1024;
const MAX_TOTAL_BYTES=512*1024;

function unavailable(){
  return new Error('AUTH_LEGAL_CONTENT_UNAVAILABLE');
}

export function createLegalContentReader(env=process.env){
  return async function readDocuments(documents){
    const configured=env.CIVILIZATION_AUTH_LEGAL_DIR;

    if(
      typeof configured!=='string' ||
      !path.isAbsolute(configured) ||
      !Array.isArray(documents) ||
      documents.length<2 ||
      documents.length>64
    ){
      throw unavailable();
    }

    try{
      const root=await fs.realpath(configured);

      if(!(await fs.stat(root)).isDirectory()){
        throw unavailable();
      }

      let total=0;
      const codes=new Set();
      const output=[];

      for(const document of documents){
        if(
          !document ||
          typeof document.code!=='string' ||
          !/^[a-z][a-z0-9_-]{0,63}$/.test(document.code) ||
          typeof document.version!=='string' ||
          !document.version ||
          !/^[0-9a-f]{64}$/.test(document.contentSha256) ||
          codes.has(document.code)
        ){
          throw unavailable();
        }

        codes.add(document.code);

        const file=path.join(
          root,document.contentSha256+'.txt'
        );

        const handle=await fs.open(
          file,
          constants.O_RDONLY |
          constants.O_NOFOLLOW |
          constants.O_NONBLOCK
        );

        try{
          const info=await handle.stat();

          if(
            !info.isFile() ||
            info.size<1 ||
            info.size>MAX_DOCUMENT_BYTES
          ){
            throw unavailable();
          }

          const buffer=Buffer.alloc(
            MAX_DOCUMENT_BYTES+1
          );

          let size=0;

          while(size<buffer.length){
            const {bytesRead}=await handle.read(
              buffer,size,buffer.length-size,null
            );

            if(bytesRead===0) break;

            size+=bytesRead;
          }

          total+=size;

          if(
            size<1 ||
            size>MAX_DOCUMENT_BYTES ||
            total>MAX_TOTAL_BYTES
          ){
            throw unavailable();
          }

          const raw=buffer.subarray(0,size);

          const digest=createHash('sha256')
            .update(raw).digest('hex');

          if(digest!==document.contentSha256){
            throw unavailable();
          }

          const content=new TextDecoder(
            'utf-8',{fatal:true}
          ).decode(raw);

          if(!content.trim()||content.includes('\u0000')){
            throw unavailable();
          }

          output.push(Object.freeze({
            code:document.code,
            version:document.version,
            contentSha256:digest,
            content
          }));

        }finally{
          await handle.close();
        }
      }

      if(!codes.has('terms')||!codes.has('privacy')){
        throw unavailable();
      }

      return Object.freeze(output);

    }catch{
      throw unavailable();
    }
  };
}
