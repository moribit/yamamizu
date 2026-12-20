import {readFile} from 'node:fs/promises';
import {createHash} from 'node:crypto';
const manifest=JSON.parse(await readFile('vendor/manifest.json','utf8'));
for(const [path,hash] of Object.entries(manifest.files)){
 if(createHash('sha256').update(await readFile('vendor/akamata/'+path)).digest('hex')!==hash)throw Error('Vendored source changed: '+path);
}
console.log(`Verified ${Object.keys(manifest.files).length} Akamata release files`);
