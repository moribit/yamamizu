import {readFile} from 'node:fs/promises';
import {R2S3} from './r2-s3.mjs';
import {synchronize} from '../worker/sync.mjs';
import {rollback} from '../worker/rollback.mjs';
const bucket=new R2S3({account:process.env.CLOUDFLARE_ACCOUNT_ID,bucket:process.env.R2_BUCKET,accessKey:process.env.R2_ACCESS_KEY_ID,secretKey:process.env.R2_SECRET_ACCESS_KEY});
// Running this script writes to the configured remote bucket. Not run during builds or tests.
if(process.argv[2]==='--rollback'){
 const value=await rollback(bucket,process.argv[3]);console.log(JSON.stringify({event:'rollback',snapshot:value.id}));
}else{
 const module=await WebAssembly.compile(await readFile('zig-out/bin/yamamizu.wasm'));
 const excluded=JSON.parse(await readFile('content/exclusions.json','utf8'));
 const revision=JSON.parse(await readFile('zig-out/build-meta.json','utf8')).revision;
 await synchronize({bucket,module,excluded,renderRevision:revision});
}
