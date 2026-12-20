// Server-side negotiation only; the browser receives no JavaScript.
export function preferredLanguage(request) {
 const saved=request.headers.get('cookie')?.split(';').map(v=>v.trim()).find(v=>/^yamamizu_lang=(ja|en)$/.test(v));
 if(saved)return saved.split('=')[1];
 let result='ja',best=-1;
 for(const part of (request.headers.get('accept-language')||'').split(',')) {
  const [tag,...parameters]=part.trim().toLowerCase().split(';');
  const language=tag.split('-')[0];if(!['ja','en'].includes(language))continue;
  const weight=parameters.find(p=>p.trim().startsWith('q='));
  const q=weight?Number(weight.trim().slice(2)):1;
  if(Number.isFinite(q)&&q>0&&q<=1&&q>best){result=language;best=q;}
 }
 return result;
}
export function negotiate(request,url) {
 const path=url.pathname,local=path.startsWith('/en/')?(path==='/en/'?'/':path.slice(3)):path;
 if(!(local==='/'||/^\/(about|visit|exhibitions(?:\/(nature|history|animals))?|facilities|journal(?:\/page\/[2-6])?|access|about-this-site)$/.test(local)))return null;
 const explicit=url.searchParams.get('lang');
 if(explicit==='ja'||explicit==='en') {
  const target=new URL(url);target.searchParams.delete('lang');
  target.pathname=explicit==='en'?(local==='/'?'/en/':'/en'+local):local;
  return {url:target,choice:explicit,status:303};
 }
 if(!path.startsWith('/en/')&&preferredLanguage(request)==='en'){
  const target=new URL(url);target.pathname=local==='/'?'/en/':'/en'+local;
  return {url:target,status:302};
 }
 return null;
}
