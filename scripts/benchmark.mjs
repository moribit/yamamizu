import {readFile,writeFile} from 'node:fs/promises';
import {gzipSync} from 'node:zlib';
import {createWasm} from '../worker/wasm.mjs';
const bytes=await readFile('zig-out/bin/yamamizu.wasm');
const module=await WebAssembly.compile(bytes);
const feedPath=process.argv[2]||'tests/fixtures/atom.xml';
const live=process.argv.length>2;
const xml=await readFile(feedPath,'utf8');
const input={xml,synced_at:'2026-12-20T00:00:00Z'};
const times=[],cpus=[];let memory=0;
for(let i=0;i<25;i++) {
 const before=process.cpuUsage(),start=performance.now();
 const app=await createWasm(module);const result=app.sync(input);
 times.push(performance.now()-start);const cpu=process.cpuUsage(before);cpus.push((cpu.user+cpu.system)/1000);memory=app.memoryBytes;
 if(result.articles.length===0) throw Error('Invalid benchmark');
}
times.sort((a,b)=>a-b);cpus.sort((a,b)=>a-b);
const home=await readFile('dist/index.html'),html=home.toString(),cssPath=html.match(/href="(\/css\/[^\"]+)"/)[1];
const css=await readFile('dist'+cssPath);const svg=await readFile('public/images/landscape.svg');
const report={measured_at:new Date().toISOString(),environment:`Node ${process.version} / ${process.platform} ${process.arch}`,input:live?'Official Atom feed, 30 entries, ephemeral input only; NOT Cloudflare CPU measurement':'Synthetic fixture, 2 entries; NOT Cloudflare CPU measurement',feed_bytes:Buffer.byteLength(xml),iterations:25,wasm_bytes:bytes.length,wasm_gzip_bytes:gzipSync(bytes).length,home_html_bytes:home.length,css_bytes:css.length,html_css_bytes:home.length+css.length,html_css_gzip_bytes:gzipSync(home).length+gzipSync(css).length,unused_original_svg_bytes:svg.length,hero_svg_transferred_bytes:0,frontend_javascript_bytes:0,external_fonts:0,wasm_memory_bytes:memory,sync_wall_median_ms:times[12],sync_wall_p95_ms:times[23],process_cpu_median_ms:cpus[12],process_cpu_p95_ms:cpus[23],process_rss_bytes:process.memoryUsage().rss,notes:'WASM memory is linear memory size, not live heap. Process RSS includes V8 and 25 short-lived instances. CPU usage includes Node/V8 overhead and concurrent runtime work. No claim about Workers Free viability from this fixture.'};
await writeFile(live?'docs/measurements-live.json':'docs/measurements.json',JSON.stringify(report,null,2)+'\n');console.log(JSON.stringify(report,null,2));
