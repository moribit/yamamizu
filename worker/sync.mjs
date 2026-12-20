import { createWasm } from './wasm.mjs';
export const FEED = 'https://yamamizuh.hatenablog.com/feed';
const LIMIT = 1024 * 1024;
export function renderedName(path) {
 const en=path.startsWith('/en/'),local=en?(path==='/en/'?'/':path.slice(3)):path,prefix=en?'en/':'';
 return local==='/'?prefix+'home.html':local==='/journal'?prefix+'journal/index.html':/^\/journal\/page\/[2-6]$/.test(local)?prefix+`journal/page/${local.split('/').at(-1)}.html`:null;
}
export async function boundedText(response, max = LIMIT) {
  const length = response.headers.get('content-length');
  if(length && (!/^\d+$/.test(length) || Number(length)>max)) { await response.body?.cancel(); throw new Error('ResponseTooLarge'); }
  if(!response.body) return '';
  const reader = response.body.getReader(), chunks = []; let size=0;
  try {
    for(;;) { const {done,value}=await reader.read(); if(done) break;
      size+=value.byteLength; if(size>max) throw new Error('ResponseTooLarge'); chunks.push(value);
    }
  } catch(e) { await reader.cancel(); throw e; } finally { reader.releaseLock(); }
  const bytes=new Uint8Array(size); let offset=0;
  for(const chunk of chunks) { bytes.set(chunk,offset); offset+=chunk.byteLength; }
  return new TextDecoder('utf-8',{fatal:true}).decode(bytes);
}
export async function readObject(bucket, key, max) {
  const object=await bucket.get(key); if(!object) return null;
  if(object.size>max) { await object.body.cancel(); throw new Error('StoredObjectTooLarge'); }
  const text=await boundedText(new Response(object.body),max);
  return { value:JSON.parse(text),etag:object.etag };
}
export function validPointer(v) {
  return v && /^[0-9a-f-]{36}$/.test(v.id) && Number.isSafeInteger(v.started_at) && Array.isArray(v.history) && v.history.length<=3 && v.history.every(id=>/^[0-9a-f-]{36}$/.test(id));
}
function validators(value) { return typeof value === 'string' && value.length<=512 && !/[\r\n\x00-\x1f]/.test(value) ? value : null; }
export async function synchronize({ bucket, module, excluded = [], fetcher = fetch, now = Date.now(), uuid = () => crypto.randomUUID(), renderRevision = "local", log = line => console.log(JSON.stringify(line)) }) {
  const started=performance.now();
  let created=[]; let committed=false;
  try {
    const old=await readObject(bucket,'current.json',16384);
    if(old && !validPointer(old.value)) throw new Error('InvalidPointer');
    if(old && old.value.started_at >= now) return {status:'superseded'};
    const policy=JSON.stringify(excluded);
    const headers=new Headers({'Accept':'application/atom+xml','User-Agent':'Yamamizu/0.1 (community museum link index; https://github.com/moribit/yamamizu)'});
    if(old?.value.policy===policy && old?.value.render_revision===renderRevision) {
      if(old.value.etag) headers.set('If-None-Match',old.value.etag);
      if(old.value.last_modified) headers.set('If-Modified-Since',old.value.last_modified);
    }
    // Fixed URL, no redirects, deadline covers headers and streaming body.
    const response=await fetcher(FEED,{headers,redirect:'manual',signal:AbortSignal.timeout(15000)});
    if(response.status>=300 && response.status!==304) { await response.body?.cancel(); throw new Error('FeedHttpStatus'); }
    let result, app;
    const synced_at=new Date(now).toISOString().replace(/\.\d{3}Z$/,'Z');
    const next={...old?.value,started_at:now,checked_at:synced_at,policy,render_revision:renderRevision,
      etag:validators(response.headers.get('etag')) || old?.value.etag || null,
      last_modified:validators(response.headers.get('last-modified')) || old?.value.last_modified || null};
    if(response.status===304) {
      await response.body?.cancel();
      if(!old || (old.value.policy!==policy || old.value.render_revision!==renderRevision)) throw new Error('UnexpectedNotModified');
    } else {
      if(response.status!==200) { await response.body?.cancel(); throw new Error('FeedHttpStatus'); }
      const type=(response.headers.get('content-type')||'').split(';')[0].trim().toLowerCase();
      if(!['application/atom+xml','application/xml','text/xml'].includes(type)) {await response.body?.cancel();throw new Error('FeedContentType');}
      const xml=await boundedText(response);
      const previous=old ? (await readObject(bucket,`snapshots/${old.value.id}/articles.json`,256*1024))?.value : [];
      if(old && !previous) throw new Error('MissingPreviousArticles');
      app=await createWasm(module);
      result=app.sync({xml,previous:previous||[],excluded,synced_at,previous_fingerprint:old?.value.fingerprint||null});
      if(result.fingerprint!==old?.value.fingerprint) {
        next.id=uuid(); if(!/^[0-9a-f-]{36}$/.test(next.id)) throw new Error('InvalidSnapshotId');
        next.fingerprint=result.fingerprint; next.content_synced_at=synced_at;
        next.history=[old?.value.id,...(old?.value.history||[])].filter(Boolean).slice(0,3);
        const prefix=`snapshots/${next.id}/`;
        const write=async (key,value,type) => {
          created.push(key);
          const saved=await bucket.put(key,value,{httpMetadata:{contentType:type}});
          if(!saved) throw new Error('R2WriteFailed');
        };
        // Sequential writes remain below six simultaneous connections.
        await write(prefix+'articles.json',JSON.stringify(result.articles),'application/json');
        for(const page of result.pages) {
          const key=renderedName(page.path);if(!key)throw Error('InvalidRenderedPath');
          await write(prefix+'rendered/'+key,page.html,'text/html; charset=utf-8');
        }
        await write(prefix+'manifest.json',JSON.stringify({id:next.id,created_at:synced_at,keys:[...created],fingerprint:result.fingerprint}),'application/json');
      }
      next.etag=validators(response.headers.get('etag'));
      next.last_modified=validators(response.headers.get('last-modified'));
    }
    const conditions=new Headers(old?{'If-Match':`"${old.etag}"`}:{'If-None-Match':'*'});
    const saved=await bucket.put('current.json',JSON.stringify(next),{onlyIf:conditions,httpMetadata:{contentType:'application/json'}});
    if(!saved) { if(created.length) await bucket.delete(created); return {status:'conflict'}; }
    committed=true;
    const status=response.status===304?'not_modified':created.length?'published':'unchanged';
    const report={event:'feed_sync',status,duration_ms:Math.round((performance.now()-started)*100)/100,wasm_memory_bytes:app?.memoryBytes||0,articles:result?.articles.length||null,snapshot:next.id};
    log(report);
    // Best-effort GC is separate from publication; its failure cannot undo CAS.
    try { await collect(bucket,now); } catch(error) {log({event:'snapshot_gc',status:'failed',error:error.message});}
    return report;
  } catch(error) {
    if(!committed && created.length) {try {await bucket.delete(created);} catch { /* sweep after grace period */ }}
    log({event:'feed_sync',status:'failed',error:error.message,duration_ms:performance.now()-started});
    throw error;
  }
}
export async function collect(bucket, now) {
  const current=await readObject(bucket,'current.json',16384);
  if(!current || !validPointer(current.value)) return;
  const keep=new Set([current.value.id,...current.value.history]);
  let cursor, deleted=0;
  // At most 4 pages / 1000 objects per run; historical fixtures never grow without bounds.
  for(let page=0;page<4;page++) {
    const list=await bucket.list({prefix:'snapshots/',limit:250,cursor});
    const keys=list.objects.filter(o=> !keep.has(o.key.split('/')[1]) && new Date(o.uploaded).getTime()<now-86400000).map(o=>o.key);
    for(let i=0;i<keys.length;i+=100) {await bucket.delete(keys.slice(i,i+100));deleted+=Math.min(100,keys.length-i);}
    if(!list.truncated) break; cursor=list.cursor;
  }
  return deleted;
}
