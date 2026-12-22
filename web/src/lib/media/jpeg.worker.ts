import { canvasBackend, loadJpegliBackend, selectBackend, type JpegBackend } from './backends';
import { encodePhoto, encodePixels } from './pipeline';
import { MediaEncodeError } from './plan';
import type { WorkerRequest, WorkerResponse } from './protocol';

interface WorkerScope {
  postMessage(message: WorkerResponse, transfer: Transferable[]): void;
  onmessage: ((event: MessageEvent<WorkerRequest>) => void) | null;
}

const scope = self as unknown as WorkerScope;
let backend: Promise<JpegBackend> | null = null;

function reply(message: WorkerResponse, transfer: Transferable[] = []): void {
  scope.postMessage(message, transfer);
}

scope.onmessage = async (event: MessageEvent<WorkerRequest>) => {
  const msg = event.data;
  if (msg.type === 'init') {
    backend = selectBackend(() => loadJpegliBackend(msg.wasmUrl), canvasBackend, msg.forceFallback);
    return;
  }
  try {
    if (!backend) throw new MediaEncodeError('media_encode_failed', 'worker not initialised');
    const b = await backend;
    if (msg.type === 'photo') {
      const photo = await encodePhoto(b, msg.file, msg.options);
      reply({ type: 'photo', id: msg.id, photo }, [photo.full.bytes.buffer, photo.thumb.bytes.buffer]);
    } else {
      const pixels = new Uint8Array(msg.pixels);
      const bytes = await encodePixels(b, pixels, msg.width, msg.height, msg.channels, msg.quality, msg.progressive);
      reply({ type: 'pixels', id: msg.id, bytes, encoder: b.name }, [bytes.buffer]);
    }
  } catch (err) {
    const code = err instanceof MediaEncodeError ? err.code : 'media_encode_failed';
    reply({ type: 'error', id: msg.id, code, message: err instanceof Error ? err.message : String(err) });
  }
};
