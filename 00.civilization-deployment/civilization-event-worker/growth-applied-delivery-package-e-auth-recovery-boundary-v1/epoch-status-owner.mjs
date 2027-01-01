import {createBrowserEpoch,cookieValue,EPOCH_COOKIE} from '../growth-applied-delivery-package-e-auth-owner-http-v1/browser-epoch.mjs';
import {createEpochStatusPgPort} from './recovery-boundary-pg.mjs';
const need=x=>{if(!x)throw Error('AUTH_EPOCH_STATUS_HOLD')};
export function createEpochStatusOwner({origin,key,clock,port}){
 const codec=createBrowserEpoch({origin,key,clock});need(typeof port?.status==='function');
 function inspectPredecessor(req){const u=new URL(req.url);need(req.method==='POST'&&u.origin===origin&&['/api/civilization/auth/epoch/challenge','/api/civilization/auth/epoch/bootstrap'].includes(u.pathname)&&!u.search&&!u.hash&&req.headers.get('origin')===origin&&req.headers.get('sec-fetch-site')==='same-origin'&&req.body===null&&cookieValue(req,'__Host-civilization_auth_session_v1')===null);return cookieValue(req,EPOCH_COOKIE)===null?null:codec.requireRequest(req)}
 return Object.freeze({inspectPredecessor,async status(req){const epoch=inspectPredecessor(req);need(epoch!==null);const s=await port.status(epoch);need(['ready','retired','blocked'].includes(s));return s}});
}
export function createEpochStatusRuntime({origin,key,clock,db,Client}){return createEpochStatusOwner({origin,key,clock,port:createEpochStatusPgPort(db,Client)})}
