import {existsSync} from 'node:fs';
import {spawn} from 'node:child_process';
const child=spawn(existsSync('node_modules/.bin/wrangler')?'node_modules/.bin/wrangler':'wrangler',['dev','--local','--ip','127.0.0.1','--port','8787'],{stdio:'inherit',env:{...process.env,WRANGLER_LOG_PATH:'/tmp/yamamizu-wrangler.log',WRANGLER_SEND_METRICS:'false'}});
child.on('exit',code=>process.exit(code||0));
