// Requires local loopback binding; deliberately separate from offline host tests.
import test from 'node:test';
import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {miniflare} from '../scripts/tooling.mjs';
import {synchronize,readObject} from '../worker/sync.mjs';
const {Miniflare,convertV4MiniflareOptions}=await miniflare();
test('real Miniflare R2: first-write exclusion, ETag CAS, immutable snapshot and 304',async()=>{
 const mf=new Miniflare(convertV4MiniflareOptions({name:'r2-test',compatibilityDate:'2026-12-16',modules:true,script:'export default {fetch(){return new Response("test")}}',r2Buckets:{CONTENT:'yamamizu-test'}}));
 try{
 const bucket=await mf.getR2Bucket('CONTENT');
 const first=await bucket.put('probe','one',{onlyIf:new Headers({'If-None-Match':'*'})});assert.ok(first);
 assert.equal(await bucket.put('probe','two',{onlyIf:new Headers({'If-None-Match':'*'})}),null);
 assert.equal(await bucket.put('probe','bad',{onlyIf:new Headers({'If-Match':'"no-match"'})}),null);
 assert.ok(await bucket.put('probe','two',{onlyIf:new Headers({'If-Match':first.httpEtag})}));
 const module=await WebAssembly.compile(await readFile('zig-out/bin/yamamizu.wasm'));
 const xml=await readFile('tests/fixtures/atom.xml','utf8');const now=Date.now();
 let result=await synchronize({bucket,module,now,fetcher:async()=>new Response(xml,{headers:{'Content-Type':'application/atom+xml',ETag:'"feed"'}}),log:()=>{}});
 assert.equal(result.status,'published');const pointer=await readObject(bucket,'current.json',16384);
 assert.ok(await bucket.get(`snapshots/${pointer.value.id}/rendered/home.html`));
 result=await synchronize({bucket,module,now:now+1,fetcher:async()=>new Response(null,{status:304}),log:()=>{}});assert.equal(result.status,'not_modified');
 }finally{await mf.dispose();}
});
