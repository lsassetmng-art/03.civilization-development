import {createHash} from 'node:crypto';

export function sessionRevision(identity){
  const id=identity?.sessionId;

  if(
    typeof id!=='string' ||
    !/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/.test(id)
  ){
    throw new Error('AUTH_SESSION_ID_INVALID');
  }

  return createHash('sha256')
    .update('civilization-session-revision-v1\0')
    .update(id,'utf8')
    .digest('hex');
}
