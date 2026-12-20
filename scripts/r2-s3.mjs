// Node-only platform adapter for an optional Actions sync. No feed parsing here.
// Uses the established AWS Signature Version 4 protocol through Node crypto.
import {createHash,createHmac} from 'node:crypto';
import {boundedText} from '../worker/sync.mjs';
const digest=value=>createHash('sha256').update(value).digest('hex');
const hmac=(key,value)=>createHmac('sha256',key).update(value).digest();
const encode=s=>encodeURIComponent(s).replace(/[!'()*]/g,c=>'%'+c.charCodeAt(0).toString(16).toUpperCase());
export class R2S3 {
 constructor({account,bucket,accessKey,secretKey,fetcher=fetch}) {
  if(!/^[a-f0-9]{32}$/.test(account||'') || !/^[a-z0-9][a-z0-9-]{1,61}[a-z0-9]$/.test(bucket||'') || !accessKey || !secretKey)throw Error('MissingOrInvalidR2Configuration');
  Object.assign(this,{account,bucket,accessKey,secretKey,fetcher});
 }
 async request(method,key='',{body='',headers={},query={}}={}) {
  if(key && !/^(current\.json|snapshots\/[a-f0-9-]{36}\/(articles\.json|manifest\.json|rendered\/(?:en\/)?(home\.html|journal\/index\.html|journal\/page\/[2-6]\.html)))$/.test(key))throw Error('InvalidR2Key');
  const host=`${this.account}.r2.cloudflarestorage.com`,path='/'+this.bucket+'/'+key.split('/').map(encode).join('/');
  const search=Object.entries(query).sort(([a],[b])=>a<b?-1:a>b?1:0).map(([k,v])=>`${encode(k)}=${encode(String(v))}`).join('&');
  const date=new Date().toISOString().replace(/[:-]|\.\d{3}/g,''),day=date.slice(0,8),payload=digest(body);
  const h=new Headers(headers);h.set('host',host);h.set('x-amz-date',date);h.set('x-amz-content-sha256',payload);
  const entries=[...h].sort(([a],[b])=>a<b?-1:a>b?1:0),signed=entries.map(([k])=>k).join(';');
  const canonical=entries.map(([k,v])=>`${k}:${v.trim().replace(/\s+/g,' ')}\n`).join('');
  const request=[method,path,search,canonical,signed,payload].join('\n');
  const scope=`${day}/auto/s3/aws4_request`,toSign=`AWS4-HMAC-SHA256\n${date}\n${scope}\n${digest(request)}`;
  const signingKey=hmac(hmac(hmac(hmac('AWS4'+this.secretKey,day),'auto'),'s3'),'aws4_request');
  const signature=createHmac('sha256',signingKey).update(toSign).digest('hex');
  h.set('Authorization',`AWS4-HMAC-SHA256 Credential=${this.accessKey}/${scope}, SignedHeaders=${signed}, Signature=${signature}`);
  const response=await this.fetcher(`https://${host}${path}${search?'?'+search:''}`,{method,headers:h,...(method==='PUT'?{body}:{}),redirect:'error',signal:AbortSignal.timeout(30000)});
  if([404,412].includes(response.status)) {await response.body?.cancel();return null;}
  if(!response.ok) {await response.body?.cancel();throw Error(`R2S3Http${response.status}`);}
  return response;
 }
 async get(key) {
  const response=await this.request('GET',key);if(!response)return null;
  const httpEtag=response.headers.get('etag');
  if(!httpEtag || !/^"[a-zA-Z0-9-]+"$/.test(httpEtag)) {await response.body?.cancel();throw Error('InvalidR2ETag');}
  return {body:response.body,size:Number(response.headers.get('content-length')||0),etag:httpEtag.slice(1,-1),httpEtag};
 }
 async put(key,value,options={}) {
  const headers=new Headers(options.onlyIf||{});
  if(options.httpMetadata?.contentType)headers.set('content-type',options.httpMetadata.contentType);
  const response=await this.request('PUT',key,{body:value,headers});if(!response)return null;
  const etag=response.headers.get('etag');await response.body?.cancel();return {etag:etag?.replaceAll('"','')};
 }
 async delete(keys) {for(const key of Array.isArray(keys)?keys:[keys]){const r=await this.request('DELETE',key);await r?.body?.cancel();}}
 async list({prefix='snapshots/',limit=250,cursor}={}) {
  if(prefix!=='snapshots/' || limit>250)throw Error('InvalidR2List');
  const response=await this.request('GET','',{query:{'list-type':'2',prefix,'max-keys':limit,...(cursor?{'continuation-token':cursor}:{})}});
  if(!response)throw Error('MissingR2Bucket');
  const xml=await boundedText(response,512*1024);
  if(xml.includes('<!DOCTYPE') || xml.includes('<!ENTITY'))throw Error('InvalidR2List');
  const objects=[];
  for(const [,item] of xml.matchAll(/<Contents>([\s\S]*?)<\/Contents>/g)) {
   const key=item.match(/<Key>([^<]+)<\/Key>/)?.[1],uploaded=item.match(/<LastModified>([^<]+)<\/LastModified>/)?.[1];
   if(!key || !/^snapshots\/[a-f0-9-]{36}\/[a-z0-9/.]+$/.test(key) || key.includes('..') || !Number.isFinite(Date.parse(uploaded)))throw Error('InvalidR2List');
   objects.push({key,uploaded:new Date(uploaded)});
  }
  const token=xml.match(/<NextContinuationToken>([^<]+)<\/NextContinuationToken>/)?.[1];
  const cursorValue=token?.replaceAll('&amp;','&').replaceAll('&lt;','<').replaceAll('&gt;','>').replaceAll('&quot;','"').replaceAll('&apos;',"'");
  return {objects,truncated:xml.includes('<IsTruncated>true</IsTruncated>'),cursor:cursorValue};
 }
}
