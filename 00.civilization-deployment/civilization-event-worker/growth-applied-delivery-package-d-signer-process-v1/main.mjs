import {createRequire} from 'node:module';
import {safeEnvironment} from './local-path.mjs';
import {startSignerService} from './service.mjs';
try{
 if(process.argv.length!==3||!safeEnvironment())throw Error('CONFIG');
 const {Client}=createRequire(import.meta.url)('pg');
 const service=await startSignerService({configPath:process.argv[2],Client});
 let closing=false;const stop=async()=>{if(closing)return;closing=true;try{await service.close();process.exitCode=0}catch{process.exitCode=1}};
 process.once('SIGTERM',stop);process.once('SIGINT',stop);console.log('R37D_SIGNER_PROCESS_READY');
}catch{console.error('R37D_SIGNER_PROCESS_HOLD');process.exitCode=1}
