// Each operation is independently committed. A retirement HOLD prevents same-tick coordination purge.
// Flow-store purge remains independent. No automatic immediate retry on unknown COMMIT.
export async function runAuthMaintenanceV2({coord,flow,retireLimit=100,limit=250}){
 if(!Number.isInteger(limit)||limit<1||limit>1000||!Number.isInteger(retireLimit)||retireLimit<1||retireLimit>100||typeof coord?.retire!=='function'||typeof coord?.purge!=='function'||typeof flow?.purge!=='function')throw Error('AUTH_MAINTENANCE_CONFIG');
 const count=(v,n)=>Number.isInteger(v)&&v>=0&&v<=n;const exact=(v,keys)=>v&&typeof v==='object'&&!Array.isArray(v)&&Object.keys(v).length===keys.length&&keys.every(k=>Object.hasOwn(v,k));
 const c=async()=>{let r;try{r=await coord.retire(retireLimit);if(!exact(r,['examined','retired'])||!count(r.examined,retireLimit)||!count(r.retired,r.examined))throw Error('AUTH_MAINTENANCE_HOLD')}catch{return {retirement:'HOLD',coord:'NOT_RUN'}}try{const p=await coord.purge(limit);return {retirement:'PASS',coord:exact(p,['rate','proof','browser'])&&Object.values(p).every(v=>count(v,limit))?'PASS':'HOLD'}}catch{return {retirement:'PASS',coord:'HOLD'}}};
 const f=async()=>{try{return count(await flow.purge(limit),limit)?'PASS':'HOLD'}catch{return 'HOLD'}};
 const [a,b]=await Promise.all([c(),f()]);return Object.freeze({...a,flow:b});
}
