import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
import {createWasm} from '../worker/wasm.mjs';
import {synchronize, boundedText, FEED, collect} from '../worker/sync.mjs';
import {rollback} from '../worker/rollback.mjs';
import {serve,security} from '../worker/serve.mjs';
const module=await WebAssembly.compile(await readFile('zig-out/bin/yamamizu.wasm'));
const xml=await readFile('tests/fixtures/atom.xml','utf8');
const now=Date.parse('2026-12-20T00:00:00Z');
const feed=(body=xml,headers={})=>new Response(body,{headers:{'content-type':'application/atom+xml',etag:'"test"',...headers}});
class Bucket {
  map=new Map(); writes=[];fail=null;
  async get(key) { const o=this.map.get(key); if(!o) return null; return {...o,body:new Response(o.text).body}; }
  async put(key,value,options={}) {
    if(this.fail && key.includes(this.fail)) throw new Error('InjectedR2Failure');
    const old=this.map.get(key);
    const cond=options.onlyIf;
    if(cond?.has('If-Match') && cond.get('If-Match')!==old?.httpEtag) return null;
    if(cond?.get('If-None-Match')==='*' && old) return null;
    const etag=createHash('sha256').update(value).digest('hex');
    const o={key,text:value,size:Buffer.byteLength(value),etag,httpEtag:`"${etag}"`,uploaded:new Date(now),httpMetadata:options.httpMetadata};
    this.map.set(key,o);this.writes.push(key);return o;
  }
  async delete(keys) {for(const key of Array.isArray(keys)?keys:[keys]) this.map.delete(key);}
  async list() {return {objects:[...this.map.values()],truncated:false};}
}
const sync=(bucket,opts={})=>synchronize({bucket,module,now,fetcher:async()=>feed(),log:()=>{},...opts});
const pointer=b=>JSON.parse(b.map.get('current.json').text);
const assets={fetch:async request=>{
 const path=new URL(request.url).pathname;
 const file='dist'+path;
 try {return new Response(await readFile(file),{headers:{'Content-Type':path.endsWith('.css')?'text/css':'text/html'}});} catch {return new Response('not found',{status:404});}
}};
test('first sync writes validated data and all HTML before pointer; bodies never persist',async()=>{
 const b=new Bucket();const r=await sync(b); assert.equal(r.status,'published');
 assert.equal(pointer(b).history.length,0); assert.equal(b.writes.at(-1),'current.json');
 const articles=JSON.parse(b.map.get(`snapshots/${pointer(b).id}/articles.json`).text);
 assert.equal(articles.length,2);assert.equal(articles[0].title,'森 & 川 <観察>');
 const saved=[...b.map.values()].map(v=>v.text).join('');
 assert.ok(!saved.includes('架空本文'));assert.ok(!saved.includes('<script>'));assert.ok(saved.includes('&lt;観察&gt;'));
 assert.ok(r.wasm_memory_bytes<=64*1024*1024);
});
test('304 and unchanged metadata preserve HTML and expose validators to fetch only',async()=>{
 const b=new Bucket();await sync(b); const id=pointer(b).id;const count=b.writes.length;
 const r=await sync(b,{now:now+1800000,fetcher:async(url,options)=>{assert.equal(url,FEED);assert.equal(options.redirect,'manual');assert.equal(options.headers.get('If-None-Match'),'"test"');return new Response(null,{status:304});}});
 assert.equal(r.status,'not_modified');assert.equal(pointer(b).id,id);assert.equal(b.writes.length,count+1);
 const same=await sync(b,{now:now+3600000});assert.equal(same.status,'unchanged');assert.equal(pointer(b).id,id);
});
test('new article and edit rotate snapshot, missing feed entries remain, exclusions remove',async()=>{
 const b=new Bucket();await sync(b);const first=pointer(b).id;
 const edited=xml.replace('森 &amp; 川','新しい森 &amp; 川');
 await sync(b,{now:now+1,fetcher:async()=>feed(edited)});
 assert.notEqual(pointer(b).id,first);assert.deepEqual(pointer(b).history,[first]);
 const one=xml.replace(/<entry><id>test:1<\/id>[\s\S]*?<\/entry>/,'');
 await sync(b,{now:now+2,fetcher:async()=>feed(one)});
 let articles=JSON.parse(b.map.get(`snapshots/${pointer(b).id}/articles.json`).text);assert.equal(articles.length,2);
 const id=articles[0].id;
 await sync(b,{now:now+3,excluded:[id],fetcher:async(_,o)=>{assert.equal(o.headers.get('If-None-Match'),null);return feed(xml);}});
 articles=JSON.parse(b.map.get(`snapshots/${pointer(b).id}/articles.json`).text);assert.equal(articles.length,1);
 const added=xml.replace('</feed>','<entry><title>架空の新記事</title><link href="https://yamamizuh.hatenablog.com/entry/new"/><updated>2026-12-20T12:00:00+09:00</updated></entry></feed>');
 await sync(b,{now:now+4,fetcher:async()=>feed(added)});
 articles=JSON.parse(b.map.get(`snapshots/${pointer(b).id}/articles.json`).text);assert.equal(articles.length,3);
});
test('HTTP failure, redirect, parsing failure, invalid content type and R2 failure keep last good pointer',async()=>{
 const b=new Bucket();await sync(b); const old=b.map.get('current.json').text;
 for(const fetcher of [async()=>new Response('error',{status:503}),async()=>new Response(null,{status:302,headers:{Location:'http://127.0.0.1/'}}),async()=>feed('<broken>'),async()=>new Response(xml,{headers:{'content-type':'text/html'}}),async()=>{throw new Error('network');}]) {
  await assert.rejects(sync(b,{now:now+1,fetcher}));assert.equal(b.map.get('current.json').text,old);
 }
 b.fail='manifest.json';await assert.rejects(sync(b,{now:now+1,fetcher:async()=>feed(xml.replace('森 &amp;','変化 &amp;'))}));assert.equal(b.map.get('current.json').text,old);
 b.fail='current.json';await assert.rejects(sync(b,{now:now+1,fetcher:async()=>feed(xml.replace('森 &amp;','変化 &amp;'))}));assert.equal(b.map.get('current.json').text,old);
});
test('concurrent sync uses CAS, losing writer cannot replace current; stale start is skipped',async()=>{
 const b=new Bucket();let count=0, release;const gate=new Promise(r=>release=r);
 const fetcher=async()=>{if(++count===2)release();await gate;return feed();};
 const results=await Promise.all([sync(b,{fetcher}),sync(b,{fetcher,now:now+1})]);
 assert.equal(results.filter(r=>r.status==='published').length,1);assert.equal(results.filter(r=>r.status==='conflict').length,1);
 assert.ok(b.map.has(`snapshots/${pointer(b).id}/manifest.json`));
 const r=await sync(b,{now:now-1,fetcher:async()=>{throw Error('must not fetch');}});assert.equal(r.status,'superseded');
});
test('R2 GC retains active and rollback snapshots, removes old orphan',async()=>{
 const b=new Bucket();await sync(b);const keep=pointer(b).id;
 await b.put('snapshots/00000000-0000-0000-0000-000000000000/articles.json','[]');
 b.map.get('snapshots/00000000-0000-0000-0000-000000000000/articles.json').uploaded=new Date(now-90000000);
 assert.equal(await collect(b,now),1);assert.ok(b.map.has(`snapshots/${keep}/manifest.json`));
});
test('pagination, cap, stable IDs, order and full_content fail closed',async()=>{
 const app=await createWasm(module);
 const entries=Array.from({length:65},(_,i)=>`<entry><title>架空 ${i}</title><link href="https://yamamizuh.hatenablog.com/entry/${i}"/><updated>2026-12-${String(1+i%20).padStart(2,'0')}T00:00:00Z</updated></entry>`).join('');
 const result=app.sync({xml:`<feed xmlns="http://www.w3.org/2005/Atom">${entries}</feed>`,synced_at:'2026-12-20T00:00:00Z'});
 assert.equal(result.articles.length,60);assert.equal(result.pages.length,14);assert.ok(result.pages.find(p=>p.path==='/journal').html.includes('aria-current="page"'));
 assert.equal(result.articles[0].id,createHash('sha256').update(result.articles[0].source_url).digest('hex'));
 assert.throws(()=>app.sync({xml,synced_at:'2026-12-20T00:00:00Z',mode:'full_content'}),/FullContentNotAuthorized/);
});
test('XXE, expansion, depth, UTF8, field length, XSS, dates, duplicates and URL attacks',async()=>{
 const app=await createWasm(module);const run=source=>app.sync({xml:source,synced_at:'2026-12-20T00:00:00Z'});
 for(const bad of ['<!DOCTYPE feed [<!ENTITY e SYSTEM "http://evil/">]>'+xml,xml.replace('森 &amp; 川','&billion;'),xml.replace('<id>test:1</id>','<a>'.repeat(33)+'</a>'.repeat(33)),xml.replace('森 &amp; 川','x'.repeat(1025)),xml.replace('/entry/2026/12/19/100000','/entry/../secret'),xml.replace('https://yamamizuh.hatenablog.com/entry/2026/12/19/100000','javascript:alert(1)'),xml.replace('2026-12-19T10:00:00+09:00','2026-02-30T10:00:00+09:00'),xml.replace('<title>森','<title xmlns="evil">森').replace('</entry></feed>','</broken></feed>')]) assert.throws(()=>run(bad));
 const xss=run(xml.replace('森 &amp; 川 &lt;観察&gt;','&lt;script&gt;alert(1)&lt;/script&gt;'));
 assert.ok(xss.pages[1].html.includes('&lt;script&gt;'));assert.ok(!xss.pages[1].html.includes('<script>'));
 const duplicate=run(xml.replace('</feed>',xml.match(/<entry>[\s\S]*?<\/entry>/)[0]+'</feed>'));assert.equal(duplicate.articles.length,2);
 await assert.rejects(boundedText(new Response(new Uint8Array([0xff]))));
 await assert.rejects(boundedText(new Response('x'.repeat(1025)),1024));
 await assert.rejects(boundedText(new Response('x',{headers:{'content-length':'99999999'}})));
 const first=run(xml);const again=run(xml);assert.equal(first.fingerprint,again.fingerprint);
});
test('public routes use snapshot, no visitor external fetch; HEAD, ETag, 404 and method/header policy',async()=>{
 const b=new Bucket();const env={CONTENT:b,ASSETS:assets,PRODUCTION:'false'};
 let response=await serve(new Request('https://example.test/'),env);assert.equal(response.status,200);assert.ok((await response.text()).includes('非公式'));
 await sync(b);
 response=await serve(new Request('https://example.test/journal'),env);assert.equal(response.status,200);assert.ok((await response.text()).includes('森 &amp; 川'));
 for(const [key,value] of Object.entries(security)) assert.equal(response.headers.get(key),value);
 assert.equal(response.headers.get('x-robots-tag'),'noindex, nofollow');
 const etag=response.headers.get('etag');response=await serve(new Request('https://example.test/journal',{headers:{'If-None-Match':etag}}),env);assert.equal(response.status,304);
 response=await serve(new Request('https://example.test/',{method:'HEAD'}),env);assert.equal(await response.text(),'');
 response=await serve(new Request('https://example.test/',{method:'POST',body:'x'}),env);assert.equal(response.status,405);
 for(const path of ['/unknown','/current.json','/snapshots/x','/journal/page/99','/%2e%2e%2fsecret','/a%00']) {response=await serve(new Request('https://example.test'+path),env);assert.equal(response.status,404);}
 const articles=JSON.parse(b.map.get(`snapshots/${pointer(b).id}/articles.json`).text);
 response=await serve(new Request(`https://example.test/journal/${articles[0].id}`),env);assert.equal(response.status,302);assert.equal(response.headers.get('location'),articles[0].source_url);
 env.PRODUCTION='true';env.HSTS='true';response=await serve(new Request('https://example.test/about'),env);assert.equal(response.headers.get('strict-transport-security'),'max-age=31536000');
});
test('published last good snapshot serves after sync error; static fallback survives storage outage',async()=>{
 const b=new Bucket();await sync(b);await assert.rejects(sync(b,{now:now+1,fetcher:async()=>feed('<broken>')}));
 let r=await serve(new Request('https://example.test/'),{CONTENT:b,ASSETS:assets});assert.ok((await r.text()).includes('森 &amp; 川'));
 r=await serve(new Request('https://example.test/'),{CONTENT:{get(){throw Error('offline');}},ASSETS:assets});assert.equal(r.status,200);
});
test('all generated pages have no browser JS, valid internal links, metadata and language',async()=>{
 const {paths}=await import('../scripts/routes.mjs');
 for(const path of paths) {
  const file=path==='/404'?'dist/404.html':`dist${path==='/'?'':path.replace(/\/$/,'')}/index.html`;
  const html=await readFile(file,'utf8');assert.ok(!/<script\b/.test(html));assert.ok(html.includes('<h1>'));assert.ok(html.includes('name="robots" content="noindex,nofollow"'));
  assert.ok(html.includes(path.startsWith('/en/')?'<html lang="en">':'<html lang="ja">'));
  for(const [,href] of html.matchAll(/href="(\/[^"#?]*)"/g)) {
   if(paths.includes(href))continue;
   assert.ok(['/favicon.svg','/site.jsonld'].includes(href) || /^\/css\/site\.[a-f0-9]{12}\.css$/.test(href),`Broken internal link ${href}`);
  }
 }
});

test('rollback validates completeness and uses conditional pointer update',async()=>{
 const b=new Bucket();await sync(b);const first=pointer(b).id;
 await sync(b,{now:now+1,fetcher:async()=>feed(xml.replace('森 &amp;','変更 &amp;'))});
 const second=pointer(b).id;await rollback(b,first,now+2);
 assert.equal(pointer(b).id,first);assert.equal(pointer(b).history[0],second);assert.equal(pointer(b).etag,null);
 await assert.rejects(rollback(b,'00000000-0000-0000-0000-000000000000'));
});

test('new renderer serves current static pages until matching snapshot is published',async()=>{
 const b=new Bucket();await sync(b);
 const response=await serve(new Request('https://example.test/'),{CONTENT:b,ASSETS:assets},undefined,'new-renderer');
 assert.equal(response.status,200);assert.ok(!(await response.text()).includes('森 &amp; 川'));
});

test('language negotiation respects preference and explicit Japanese return',async()=>{
 const env={CONTENT:new Bucket(),ASSETS:assets};
 let response=await serve(new Request('https://example.test/',{headers:{'Accept-Language':'en-US,en;q=0.9,ja;q=0.7'}}),env);
 assert.equal(response.status,302);assert.equal(response.headers.get('location'),'https://example.test/en/');assert.equal(response.headers.get('cache-control'),'private, no-store');
 response=await serve(new Request('https://example.test/visit',{headers:{'Accept-Language':'en'}}),env);assert.equal(response.headers.get('location'),'https://example.test/en/visit');
 response=await serve(new Request('https://example.test/?lang=ja',{headers:{'Accept-Language':'en'}}),env);assert.equal(response.status,303);assert.ok(response.headers.get('set-cookie').startsWith('yamamizu_lang=ja;'));
 response=await serve(new Request('https://example.test/',{headers:{'Accept-Language':'en',Cookie:'yamamizu_lang=ja'}}),env);assert.equal(response.status,200);
 response=await serve(new Request('https://example.test/',{headers:{'Accept-Language':'ja,en;q=0.5'}}),env);assert.equal(response.status,200);
});
