import {mkdir,writeFile} from 'node:fs/promises';
import lighthouse from 'lighthouse';
import {launch} from 'chrome-launcher';
import {chromium} from 'playwright';
await mkdir('artifacts/lighthouse',{recursive:true});
const chrome=await launch({chromePath:chromium.executablePath(),chromeFlags:['--headless','--no-sandbox','--disable-dev-shm-usage']});
try{
 const result=await lighthouse(process.env.TEST_URL||'http://127.0.0.1:8787/',{port:chrome.port,output:['html','json'],onlyCategories:['performance','accessibility'],logLevel:'error'});
 await writeFile('artifacts/lighthouse/home.html',result.report[0]);await writeFile('artifacts/lighthouse/home.json',result.report[1]);
 const summary={performance:result.lhr.categories.performance.score*100,accessibility:result.lhr.categories.accessibility.score*100,LCP_ms:result.lhr.audits['largest-contentful-paint'].numericValue,CLS:result.lhr.audits['cumulative-layout-shift'].numericValue};
 await writeFile('artifacts/lighthouse/summary.json',JSON.stringify(summary,null,2));console.log(summary);
 // Scores are measurements, not a hard CI gate on shared runners.
}finally{await chrome.kill();}
