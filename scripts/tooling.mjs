import {createRequire} from 'node:module';
const require=createRequire(import.meta.url);
export async function miniflare(){
 const pkg=require.resolve('wrangler/package.json');
 return import(createRequire(pkg).resolve('miniflare'));
}
