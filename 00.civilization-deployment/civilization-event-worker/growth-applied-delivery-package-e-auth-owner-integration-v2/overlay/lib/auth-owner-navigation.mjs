// Navigation only. The DB session and handoff endpoint remain the authorities.
const aliases={audience:['requested_os_code','requestedOsCode'],state:['handoff_state','handoffState'],challenge:['code_challenge','codeChallenge'],method:['code_challenge_method','codeChallengeMethod']};
function one(params,keys){const found=keys.flatMap(k=>params.getAll(k));if(found.length>1)throw Error('duplicate');return found[0]??null;}
function canonicalChallenge(s){if(typeof s!=='string'||!/^[A-Za-z0-9_-]{43}$/.test(s))return false;return /[AEIMQUYcgkosw048]$/.test(s);}
export function authOwnerNavigation(search,locale){
 try{
  if(typeof search!=='string'||search.length>8192||!['ja','en'].includes(locale))throw Error('invalid');
  const p=new URLSearchParams(search),audience=one(p,aliases.audience)??'civilization',state=one(p,aliases.state),challenge=one(p,aliases.challenge),method=one(p,aliases.method);
  // Legacy access tokens and custom redirect destinations require an owner migration, not implicit trust.
  if(p.has('aerial_access_token')||p.has('aerialAccessToken'))throw Error('legacy token');
  const q=new URLSearchParams({locale_code:locale==='en'?'en-us':'ja-jp',language_code:locale});
  if(audience==='civilization'){
   if(state!==null||challenge!==null||method!==null)throw Error('unexpected handoff');
   const after=one(p,['after_login_path']);
   if(after!==null&&after!=='/civilization-menu')throw Error('unsupported path');
   return Object.freeze({status:'ready',destination:'/civilization-menu?'+q,login:'/login?'+q,signup:'/signup?'+q});
  }
  if(!['persona','aiworker'].includes(audience)||! /^[A-Za-z0-9_-]{43,128}$/.test(state??'')||!canonicalChallenge(challenge)||method!=='S256')throw Error('handoff');
  const h=new URLSearchParams({requested_os_code:audience,handoff_state:state,code_challenge:challenge,code_challenge_method:method});
  for(const [k,v] of h)q.set(k,v);
  return Object.freeze({status:'ready',destination:'/api/civilization/auth/continue?'+h,login:'/login?'+q,signup:'/signup?'+q});
 }catch{return Object.freeze({status:'unsupported'});}
}
