const encoder = new TextEncoder();
const decoder = new TextDecoder('utf-8', { fatal: true });
export async function createWasm(module) {
  const instance = await WebAssembly.instantiate(module, { akamata_env: { akamata_monotonic_ns: () => BigInt(Math.floor(performance.now()*1e6)) } });
  const x = instance.exports;
  function invoke(text, fn, resultPtr, resultLen, max) {
    const bytes = encoder.encode(text);
    if (bytes.length > 2 * 1024 * 1024) throw new Error('InputTooLarge');
    const ptr = x.alloc(bytes.length);
    if (!ptr) throw new Error('AllocationFailed');
    try {
      new Uint8Array(x.memory.buffer, ptr, bytes.length).set(bytes);
      const rc = fn(ptr, bytes.length);
      if (!rc) {
        const p = resultPtr(), n = resultLen();
        if (n > max || p + n > x.memory.buffer.byteLength) throw new Error('InvalidWasmOutput');
        return decoder.decode(new Uint8Array(x.memory.buffer, p, n));
      }
      throw new Error(decoder.decode(new Uint8Array(x.memory.buffer, x.sync_error_ptr(), x.sync_error_len())));
    } finally { x.dealloc(ptr, bytes.length); }
  }
  return {
    get memoryBytes() { return x.memory.buffer.byteLength; },
    sync(input) { return JSON.parse(invoke(JSON.stringify(input), x.sync_feed, x.sync_output_ptr, x.sync_output_len, 2 * 1024 * 1024)); },
    page(path) {
      if (x.akamata_init() !== 0) throw new Error('AkamataInitializationFailed');
      const bytes = encoder.encode(`GET ${path} HTTP/1.1\r\nhost: localhost\r\ncontent-length: 0\r\n\r\n`);
      const p = x.alloc(bytes.length); if (!p) throw new Error('AllocationFailed');
      let result = 0;
      try {
        new Uint8Array(x.memory.buffer, p, bytes.length).set(bytes);
        result = x.handle_fetch(p, bytes.length);
        if (!result) throw new Error('AkamataDispatchFailed');
        const n = x.last_response_length();
        if (n > 128 * 1024 || result + n > x.memory.buffer.byteLength) throw new Error('InvalidWasmOutput');
        const response = decoder.decode(new Uint8Array(x.memory.buffer, result, n));
        const split = response.indexOf('\r\n\r\n');
        if (split < 0) throw new Error('InvalidHttpResponse');
        return { status: Number(response.split(' ')[1]), html: response.slice(split + 4) };
      } finally { x.dealloc(p, bytes.length); if (result) x.dealloc(result, x.last_response_length()); }
    },
  };
}
