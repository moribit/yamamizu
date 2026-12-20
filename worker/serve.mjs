import {negotiate} from './language.mjs';
import { readObject, validPointer, renderedName } from './sync.mjs';
export const security = {
 'Content-Security-Policy':"default-src 'none'; style-src 'self'; img-src 'self'; font-src 'self'; script-src 'none'; connect-src 'none'; base-uri 'none'; form-action 'none'; frame-ancestors 'none'",
 'X-Content-Type-Options':'nosniff','X-Frame-Options':'DENY','Referrer-Policy':'strict-origin-when-cross-origin','Permissions-Policy':'camera=(), microphone=(), geolocation=()',
};
export async function protect(response, request, env) {
  const headers=new Headers(response.headers);
  for(const [key,value] of Object.entries(security)) headers.set(key,value);
  if(env.PRODUCTION!=='true') headers.set('X-Robots-Tag','noindex, nofollow');
  if(env.PRODUCTION==='true' && env.HSTS==='true' && new URL(request.url).protocol==='https:') headers.set('Strict-Transport-Security','max-age=31536000');
  if(!headers.has('Cache-Control')) headers.set('Cache-Control',response.status>=400?'no-store':'public, max-age=0, must-revalidate');
  if(/^\/(css\/site\.[a-f0-9]{12}\.css|images\/landscape\.[a-f0-9]{12}\.svg|images\/museum(?:-small)?\.[a-f0-9]{12}\.webp)$/.test(new URL(request.url).pathname) && response.status===200) headers.set('Cache-Control','public, max-age=31536000, immutable');
  headers.delete('set-cookie');
  if(request.method==='HEAD') await response.body?.cancel();
  return new Response(request.method==='HEAD'?null:response.body,{status:response.status,headers});
}

export async function serve(request,env,ctx,renderRevision) {
  if(!['GET','HEAD'].includes(request.method)) return protect(new Response('Method not allowed',{status:405,headers:{Allow:'GET, HEAD'}}),request,env);
  const url=new URL(request.url),path=url.pathname;
  const localPath=path.startsWith('/en/')?(path==='/en/'?'/':path.slice(3)):path;
  if(path.includes('%') || path.includes('\\') || path.includes('//')) return protect(new Response('Not found',{status:404}),request,env);
  const language=negotiate(request,url);
  if(language){
    const response=await protect(new Response(null,{status:language.status,headers:{Location:language.url.href,'Cache-Control':'private, no-store',Vary:'Accept-Language, Cookie'}}),request,env);
    if(language.choice)response.headers.set('Set-Cookie',`yamamizu_lang=${language.choice}; Path=/; Max-Age=31536000; Secure; HttpOnly; SameSite=Lax`);
    return response;
  }

  try {
    const name=renderedName(path);
    if(name && env.CONTENT) {
      const pointer=await readObject(env.CONTENT,'current.json',16384);
      if(pointer && (!renderRevision || pointer.value.render_revision===renderRevision)) {
        if(!validPointer(pointer.value)) throw new Error('InvalidPointer');
        const cache = typeof caches !== 'undefined' && ctx ? caches.default : null;
        // Cache by immutable snapshot ID. current.json is always read first,
        // so a pointer switch never serves the previous snapshot's cache entry.
        const cacheKey=new Request(new URL(`/__snapshot/${pointer.value.id}/${name}`,request.url).origin+`/__snapshot/${pointer.value.id}/${name}`);
        const cached=cache ? await cache.match(cacheKey) : null;
        if(cached) {
          const headers=new Headers(cached.headers);headers.set('Cache-Control','public, max-age=0, must-revalidate');
          if(request.headers.get('If-None-Match')===headers.get('etag')) {await cached.body?.cancel();return protect(new Response(null,{status:304,headers}),request,env);}
          return protect(new Response(cached.body,{headers}),request,env);
        }
        const object=await env.CONTENT.get(`snapshots/${pointer.value.id}/rendered/${name}`);
        if(object) {
          if(object.size>128*1024) {await object.body.cancel();throw new Error('HtmlTooLarge');}
          const headers=new Headers({'Content-Type':'text/html; charset=utf-8','Cache-Control':'public, max-age=0, must-revalidate',ETag:object.httpEtag});
          if(request.headers.get('If-None-Match')===object.httpEtag) {await object.body.cancel();return protect(new Response(null,{status:304,headers}),request,env);}
          const response=new Response(object.body,{headers});
          if(cache && request.method==='GET') {
            const stored=response.clone();const cacheHeaders=new Headers(headers);cacheHeaders.set('Cache-Control','public, max-age=31536000, immutable');
            ctx.waitUntil(cache.put(cacheKey,new Response(stored.body,{headers:cacheHeaders})).catch(error=>console.error(JSON.stringify({event:'cache_put',error:error.message}))));
          }
          return protect(response,request,env);
        }
        // Missing page 2+ must be a 404, never an older static list.
        if(/^\/journal\/page\//.test(localPath)) return await notFound(request,env);
      }
    }
    if(/^\/journal\/[a-f0-9]{64}$/.test(localPath)) {
      const pointer=await readObject(env.CONTENT,'current.json',16384);
      if(pointer && validPointer(pointer.value)) {
        const articles=await readObject(env.CONTENT,`snapshots/${pointer.value.id}/articles.json`,256*1024);
        const article=articles?.value.find(a=>a.id===path.split('/').at(-1));
        if(article && /^https:\/\/yamamizuh\.hatenablog\.com\/entry\/[a-zA-Z0-9_/-]+$/.test(article.source_url)) return protect(new Response(null,{status:302,headers:{Location:article.source_url,'Cache-Control':'no-store'}}),request,env);
      }
    }
    if(localPath==='/' || /^\/(about|visit|exhibitions(?:\/(nature|history|animals))?|facilities|journal|access|about-this-site)$/.test(localPath) || /^\/journal\/page\/[2-6]$/.test(localPath) || /^\/(css\/site\.[a-f0-9]{12}\.css|images\/landscape\.[a-f0-9]{12}\.svg|images\/museum(?:-small)?\.[a-f0-9]{12}\.webp|favicon\.svg|robots\.txt|sitemap\.xml|site\.jsonld)$/.test(path)) {
      const clean=new URL(request.url);clean.search='';
      if(!/\.[a-z]+$/.test(path)) clean.pathname=(path==='/'?'':path.replace(/\/$/,''))+'/index.html';
      const response=await env.ASSETS.fetch(new Request(clean,{method:request.method}));
      return protect(response,request,env);
    }
    return await notFound(request,env);
  } catch(error) {
    console.error(JSON.stringify({event:'serve',status:'storage_error',error:error.message}));
    // On a storage outage the generated base pages still work. No network feed fetch.
    if(localPath==='/' || localPath==='/journal') {
      const response=await env.ASSETS.fetch(new Request(new URL((path.startsWith('/en/')?'/en':'')+(localPath==='/'?'/index.html':'/journal/index.html'),request.url),{method:request.method}));
      return protect(response,request,env);
    }
    return protect(new Response('情報を読み込めません。時間をおいて再度お試しください。',{status:503,headers:{'Content-Type':'text/plain; charset=utf-8'}}),request,env);
  }
}
async function notFound(request,env) {
 const response=await env.ASSETS.fetch(new Request(new URL('/404.html',request.url)));
 return protect(new Response(response.body,{status:404,headers:{'Content-Type':'text/html; charset=utf-8','Cache-Control':'no-store'}}),request,env);
}
