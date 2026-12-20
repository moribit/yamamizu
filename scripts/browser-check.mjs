import {readFile,mkdir,writeFile} from 'node:fs/promises';
import {chromium} from 'playwright';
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
   if(await page.evaluate(()=>document.documentElement.scrollWidth>innerWidth)) {
    await page.screenshot({path:'artifacts/screenshots/text-200-overflow.png',fullPage:true});
    const elements=await page.evaluate(()=>[...document.querySelectorAll('body *')].filter(el=>el.getBoundingClientRect().right>innerWidth).slice(0,12).map(el=>({tag:el.tagName,class:el.className,text:el.textContent.slice(0,70)})));
    throw Error('200% text overflow: '+JSON.stringify(elements));
   }
   await page.screenshot({path:'artifacts/screenshots/text-200-320.png',fullPage:true});
  }
  await context.close();
 }
 const languagePage=await browser.newPage({javaScriptEnabled:false});
 await languagePage.goto(base+'/');
 await languagePage.getByRole('link',{name:'EN',exact:true}).click();
 await languagePage.waitForURL(base+'/en/');
 if(await languagePage.locator('html').getAttribute('lang')!=='en') throw Error('English switch failed');
 await languagePage.getByRole('link',{name:'日本語',exact:true}).click();
 await languagePage.waitForURL(base+'/');
 if(await languagePage.locator('html').getAttribute('lang')!=='ja') throw Error('Japanese return failed');
 const page=await browser.newPage();const response=await page.goto(base+'/missing-page');if(response.status()!==404)throw Error('404 response');
 await writeFile('artifacts/browser-results.json',JSON.stringify(results,null,2));
 console.log(`${results.length} page/viewport checks passed; screenshots in artifacts/screenshots`);
} finally {await browser.close();}
