import {readFile} from 'node:fs/promises';
import {miniflare} from './tooling.mjs';
import {synchronize} from '../worker/sync.mjs';
const {Miniflare,convertV4MiniflareOptions}=await miniflare();
const args=process.argv.slice(2),fixture=args[0]==='--fixture'?args[1]:null;
if(!fixture && args[0]!=='--live') throw Error('Usage: node scripts/sync-local.mjs --live | --fixture tests/fixtures/atom.xml');
const module=await WebAssembly.compile(await readFile('zig-out/bin/yamamizu.wasm'));
const mf=new Miniflare({...convertV4MiniflareOptions({name:'yamamizu-local',compatibilityDate:'2026-12-16',modules:true,script:'export default {fetch(){return new Response("local only")}}',r2Buckets:{CONTENT:'yamamizu-content'}}),resourcePersistencePath:'.wrangler/state/v3'});
try {
 const bucket=await mf.getR2Bucket('CONTENT');
 const excluded=JSON.parse(await readFile('content/exclusions.json','utf8'));
 if(fixture) console.log('LOCAL SYNTHETIC FIXTURE: never upload this state to production.');
 await synchronize({bucket,module,excluded,renderRevision:JSON.parse(await readFile('zig-out/build-meta.json','utf8')).revision,...(fixture?{fetcher:async()=>new Response(await readFile(fixture),{headers:{'content-type':'application/atom+xml'}})}:{})});
} finally {await mf.dispose();}
