// Internal coordinator-only preflight. This module has no write/commit path.
const need=x=>{if(!x)throw Error('R37E_PRIVATE_PREFLIGHT_DENIED')};
const personaMethods=['read','readApproval','readInitialHistory','requirePin','session','active'];
const civilizationMethods=['read','actor','target'];
function readPort(t,names){const a=t.authority;return Object.freeze(Object.fromEntries(names.map(k=>{need(typeof a?.[k]==='function');return [k,a[k].bind(a)]})));}
// Testable transaction lifecycle; trusted in-process callers only. No user-supplied work or SQL.
export async function verifyAuthorityTransactions(openRole,auth,clock){
 let p,c,expires=null,cleanup=true;
 try{
  p=await openRole('issuer');need(await p.lock()===true);
  c=await openRole('peer');need(await c.lock()===true);
  const ports=Object.freeze({authority:Object.freeze({persona:readPort(p,personaMethods),civilization:readPort(c,civilizationMethods)})});
  const cmd=await auth.build(ports,clock());
  need(Number.isSafeInteger(cmd?.proof?.expires_at));
  need(await p.check()===true&&await c.check()===true);
  expires=cmd.proof.expires_at;
 }catch{expires=null;}finally{
  for(const t of [c,p])if(t){try{await t.rollback()}catch{cleanup=false}}
  for(const t of [c,p])if(t){try{await t.close()}catch{cleanup=false}}
 }
 return cleanup&&expires!==null&&clock()<expires;
}
