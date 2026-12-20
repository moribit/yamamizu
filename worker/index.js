import wasm from '../zig-out/bin/yamamizu.wasm';
import meta from '../zig-out/build-meta.json';
import excluded from '../content/exclusions.json';
import { synchronize } from './sync.mjs';
import { serve } from './serve.mjs';
export default {
  fetch: serve,
  async scheduled(controller, env, ctx) {
    ctx.waitUntil(synchronize({ bucket: env.CONTENT, module: wasm, excluded, renderRevision: meta.revision, now: controller.scheduledTime }));
  },
};
