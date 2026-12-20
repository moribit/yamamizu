import {readFileSync} from 'node:fs';
const articles=JSON.parse(readFileSync(new URL('../content/initial-journal.json',import.meta.url),'utf8'));
const excluded=JSON.parse(readFileSync(new URL('../content/exclusions.json',import.meta.url),'utf8'));
const count=articles.filter(a=>!excluded.includes(a.id)&&!excluded.includes(a.source_url)).length;
export const basePaths = ['/', '/about', '/visit', '/exhibitions', '/exhibitions/nature', '/exhibitions/history', '/exhibitions/animals', '/facilities', '/journal', '/access', '/about-this-site', '/en/', '/404'];
const jaPaths=[...basePaths,...Array.from({length:Math.max(0,Math.ceil(count/10)-1)},(_,i)=>`/journal/page/${i+2}`)];
export const paths=[...jaPaths,...jaPaths.filter(p=>!['/en/','/404','/'].includes(p)).map(p=>'/en'+p)];
