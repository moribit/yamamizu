import {readFile,mkdir,writeFile} from 'node:fs/promises';
import {createRequire} from 'node:module';
const require=createRequire(import.meta.url);
const {chromium}=await import(process.env.PLAYWRIGHT_MODULE||require.resolve('playwright'));
const {paths}=await import('./routes.mjs');
const base=process.env.TEST_URL||'http://127.0.0.1:8787';
await mkdir('artifacts/screenshots',{recursive:true});
const browser=await chromium.launch({headless:true});
const results=[];
try {
 for(const width of [320,375,390,768,1024,1440]) {
  const context=await browser.newContext({viewport:{width,height:960},javaScriptEnabled:false});
  const page=await context.newPage();
  for(const path of paths.filter(p=>p!='/404')) {
   const response=await page.goto(base+path);if(response.status()!==200) throw Error(`HTTP ${response.status()} ${path}`);
   const overflow=await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth);
   if(overflow) throw Error(`Horizontal overflow ${width} ${path}`);
   if(await page.locator('h1').count()!==1) throw Error(`Heading structure ${path}`);
   if(await page.locator('script').count()!==0) throw Error('Browser scripts present');
   await page.keyboard.press('Tab');
   const focused=await page.evaluate(()=>document.activeElement?.classList.contains('skip'));
   if(!focused) throw Error('Skip link is not the first focus target');
   await page.evaluate(()=>document.activeElement?.blur());
   if(['/', '/visit', '/journal', '/en/'].includes(path)) await page.screenshot({path:`artifacts/screenshots/${path==='/'?'home':path.replaceAll('/','-').replace(/^-|-$/g,'')}-${width}.png`,fullPage:true});
   results.push({width,path,overflow:false,javascript:false});
  }
  if(width===320) {
   await page.goto(base+'/');await page.evaluate(()=>{document.documentElement.style.fontSize='200%';});
   if(await page.evaluate(()=>parseFloat(getComputedStyle(document.documentElement).fontSize))<30) throw Error('Text enlargement was not applied');
   if(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth)) throw Error('200% text overflow');
  }
  await context.close();
 }
 const page=await browser.newPage();const response=await page.goto(base+'/missing-page');if(response.status()!==404)throw Error('404 response');
 await writeFile('artifacts/browser-results.json',JSON.stringify(results,null,2));
 console.log(`${results.length} page/viewport checks passed; screenshots in artifacts/screenshots`);
} finally {await browser.close();}
