// Test-only raw TCP fault injector. TLS remains end-to-end; no decrypted payload or keys.
import net from 'node:net';
import {once} from 'node:events';
const need=x=>{if(!x)throw Error('R37D_FAULT_PROXY_DENIED')};
export async function openLoopbackFaultProxy({targetPort,deadlineMs=5000}={}){
 need(Number.isInteger(targetPort)&&targetPort>1024&&targetPort<=65535&&Number.isInteger(deadlineMs)&&deadlineMs>=100&&deadlineMs<=30000);
 let pair=null,used=false,closed=false,armed=null,blocked=0,cut=false,alarm=null,wait=null;
 let closePromise;
 const clear=()=>{if(alarm!==null){clearTimeout(alarm);alarm=null}};
 const settle=(e)=>{if(wait){const w=wait;wait=null;e?w.reject(e):w.resolve(Object.freeze({direction:armed,blockedBytes:blocked}))}};
 const destroy=()=>{clear();if(pair){pair.client.destroy();pair.upstream.destroy()}};
 const fail=e=>{settle(e);destroy()};
 const server=net.createServer({allowHalfOpen:false},client=>{
  client.on('error',()=>{});if(used||closed){client.destroy();return}used=true;
  const upstream=net.createConnection({host:'127.0.0.1',port:targetPort});pair={client,upstream,ready:false};
  const onError=()=>fail(Error('R37D_PROXY_CONNECTION_FAILED'));upstream.on('error',onError);client.on('error',onError);
  upstream.once('connect',()=>{pair.ready=true});
  function forward(from,to,direction){from.on('data',chunk=>{if(cut||closed)return;if(armed===direction){blocked+=chunk.length;settle();return}if(!to.write(chunk)){from.pause();to.once('drain',()=>{if(!closed&&!cut)from.resume()})}})}
  forward(client,upstream,'toServer');forward(upstream,client,'toClient');
  for(const [a,b] of [[client,upstream],[upstream,client]])a.once('close',()=>{b.destroy();if(!cut&&!closed)fail(Error('R37D_PROXY_EARLY_CLOSE'))});
 });
 server.listen({host:'127.0.0.1',port:0,exclusive:true});await once(server,'listening');server.on('error',()=>fail(Error('R37D_PROXY_SERVER_ERROR')));
 const endpoint=server.address();need(endpoint?.address==='127.0.0.1'&&endpoint.port!==targetPort);
 return Object.freeze({host:'127.0.0.1',port:endpoint.port,
  arm(direction){need(!closed&&!cut&&pair?.ready&& !pair.client.destroyed&&!pair.upstream.destroyed&&armed===null&&['toServer','toClient'].includes(direction));armed=direction;alarm=setTimeout(()=>fail(Error('R37D_PROXY_DEADLINE')),deadlineMs)},
  waitForBlocked(){need(armed!==null&&!closed&&!cut&&!wait&&pair&&!pair.client.destroyed&&!pair.upstream.destroyed);if(blocked>0)return Promise.resolve(Object.freeze({direction:armed,blockedBytes:blocked}));return new Promise((resolve,reject)=>{wait={resolve,reject}})},
  cut(){need(!closed&&!cut&&armed!==null&&blocked>0&&pair&&!pair.client.destroyed&&!pair.upstream.destroyed);cut=true;destroy();return Object.freeze({direction:armed,blockedBytes:blocked,cut:true})},
  close(){if(closePromise)return closePromise;closed=true;settle(Error('R37D_PROXY_CLOSED'));destroy();closePromise=new Promise((resolve,reject)=>server.close(e=>e?reject(e):resolve()));return closePromise}
 });
}
