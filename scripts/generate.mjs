import { readFile, writeFile, mkdir, cp, rm } from 'node:fs/promises';
import { createHash } from 'node:crypto';
import { createWasm } from '../worker/wasm.mjs';
import {paths} from './routes.mjs';
const config = JSON.parse(await readFile('content/site.json', 'utf8'));
const origin = new URL(config.origin);
if (origin.protocol !== 'https:' || origin.pathname !== '/' || origin.search || origin.hash || origin.username || origin.password) throw new Error('Set a plain HTTPS origin');
if(config.publication_mode !== 'link_only') throw new Error('Full content is not implemented or authorized');
if(config.contact_url && !/^https:\/\/[^\s<>"']+$/.test(config.contact_url)) throw new Error('Invalid contact URL');
if(config.production && (origin.hostname.endsWith('.invalid') || !config.contact_url)) throw new Error('Production needs a real origin and contact URL');
const module = await WebAssembly.compile(await readFile('zig-out/bin/yamamizu.wasm'));
await writeFile('zig-out/build-meta.json',JSON.stringify({revision:createHash('sha256').update(await readFile('zig-out/bin/yamamizu.wasm')).digest('hex')}));
await rm('dist', { recursive: true, force: true });
await mkdir('dist', { recursive: true });
await cp('public', 'dist', { recursive: true });
for (const [source,stem,extension] of [['public/css/site.css','css/site','css'],['public/images/landscape.svg','images/landscape','svg'],['public/images/museum.webp','images/museum','webp'],['public/images/museum-small.webp','images/museum-small','webp']]) {
  const bytes=await readFile(source),digest=createHash('sha256').update(bytes).digest('hex').slice(0,12);
  await writeFile(`dist/${stem}.${digest}.${extension}`,bytes);
  await rm(`dist/${stem}.${extension}`);
}
for (const path of paths) {
  const app = await createWasm(module);
  const {status, html} = app.page(path);
  if(status !== (path === '/404' ? 404 : 200)) throw new Error(`Bad route ${path}: ${status}`);
  const file = path === '/404' ? 'dist/404.html' : `dist${path === '/' ? '' : path.replace(/\/$/, '')}/index.html`;
  await mkdir(file.slice(0, file.lastIndexOf('/')), { recursive: true });
  await writeFile(file, html);
}
const escape = text => text.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;');
await writeFile('dist/sitemap.xml', `<?xml version="1.0" encoding="UTF-8"?><urlset xmlns="http://www.sitemaps.org/schemas/sitemap/0.9">${paths.filter(p=>p!='/404').map(p=>`<url><loc>${escape(config.origin+p)}</loc></url>`).join('')}</urlset>`);
await writeFile('dist/robots.txt', config.production ? `User-agent: *\nAllow: /\nSitemap: ${config.origin}/sitemap.xml\n` : 'User-agent: *\nDisallow: /\n');
// A separate application/ld+json resource avoids allowing inline script in CSP.
await writeFile('dist/site.jsonld', JSON.stringify({'@context':'https://schema.org','@type':'WebSite',name:'Yamamizu — 非公式博物館案内',url:config.origin,publisher:{'@type':'Organization',name:'Mimoc'},description:'Community-maintained unofficial information website. Not operated by the museum or Higashi Village.'}));
await writeFile('dist/_headers', `/*\n  Content-Security-Policy: default-src 'none'; style-src 'self'; img-src 'self'; font-src 'self'; script-src 'none'; connect-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'\n  X-Content-Type-Options: nosniff\n  X-Frame-Options: DENY\n  Referrer-Policy: strict-origin-when-cross-origin\n  Permissions-Policy: camera=(), microphone=(), geolocation=()\n${config.production?'':'  X-Robots-Tag: noindex, nofollow\n'}`);
console.log(`Generated ${paths.length} Akamata pages`);
