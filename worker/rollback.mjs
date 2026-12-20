import {readObject,validPointer} from './sync.mjs';
export async function rollback(bucket,id,now=Date.now()) {
  const current=await readObject(bucket,'current.json',16384);
  if(!current || !validPointer(current.value) || !current.value.history.includes(id)) throw Error('RollbackTargetNotRetained');
  const manifest=await readObject(bucket,`snapshots/${id}/manifest.json`,32768);
  if(!manifest || manifest.value.id!==id || !Array.isArray(manifest.value.keys) || manifest.value.keys.length>15 || !/^[a-f0-9]{64}$/.test(manifest.value.fingerprint)) throw Error('MissingRollbackManifest');
  for(const key of manifest.value.keys) {
    if(!key.startsWith(`snapshots/${id}/`) || key.includes('..')) throw Error('InvalidManifest');
    const object=await bucket.get(key);if(!object) throw Error('IncompleteRollback');await object.body.cancel();
  }
  const value={...current.value,id,fingerprint:manifest.value.fingerprint,started_at:Math.max(now,current.value.started_at+1),history:[current.value.id,...current.value.history.filter(x=>x!==id)].slice(0,3),content_synced_at:manifest.value.created_at,rolled_back_at:new Date(now).toISOString()};
  // Force revalidation on next sync, rather than retaining stale feed validators.
  value.etag=null;value.last_modified=null;
  const result=await bucket.put('current.json',JSON.stringify(value),{onlyIf:new Headers({'If-Match':`"${current.etag}"`}),httpMetadata:{contentType:'application/json'}});
  if(!result) throw Error('RollbackConflict');
  return value;
}
