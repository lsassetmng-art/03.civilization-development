// Scheduler entry contract: one bounded batch per independent role, no retry on uncertain commit.
export async function runAuthMaintenance({coord,flow,limit=250}){
 if(!Number.isInteger(limit)||limit<1||limit>1000||typeof coord?.purge!=='function'||typeof flow?.purge!=='function')throw Error('AUTH_MAINTENANCE_CONFIG');
 const results=await Promise.allSettled([Promise.resolve().then(()=>coord.purge(limit)),Promise.resolve().then(()=>flow.purge(limit))]);
 const [c,f]=results;const count=x=>Number.isInteger(x)&&x>=0&&x<=limit;
 return Object.freeze({coord:c.status==='fulfilled'&&c.value&&['rate','proof','browser'].every(k=>count(c.value[k]))?'PASS':'HOLD',flow:f.status==='fulfilled'&&count(f.value)?'PASS':'HOLD'});
}
