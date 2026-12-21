import { DEFAULT_LIMITS, type MediaLimits } from './limits';
import { photoEncoder, POSTER_DEFAULTS, type EncodedImage } from './encoder';
import { bitrateLadder, planVideoSize, posterTime, type Window } from './videoPlan';

export interface VideoProbe {
  duration: number;
  width: number;
  height: number;
}

export interface TranscodedVideo {
  blob: Blob;
  width: number;
  height: number;
  duration: number;
  poster: EncodedImage;
  posterThumb: EncodedImage;
}

let support: Promise<boolean> | null = null;

export function videoSupported(): Promise<boolean> {
  support ??= (async () => {
    if (typeof VideoEncoder === 'undefined' || typeof VideoDecoder === 'undefined') return false;
    try {
      const result = await VideoEncoder.isConfigSupported({ codec: 'avc1.640028', width: 1920, height: 1080, bitrate: 3_000_000, framerate: 30 });
      return result.supported === true;
    } catch {
      return false;
    }
  })();
  return support;
}

async function open(file: Blob) {
  const mb = await import('./mb');
  const input = new mb.Input({ source: new mb.BlobSource(file), formats: [mb.MP4, mb.QTFF, mb.WEBM, mb.MATROSKA] });
  return { mb, input };
}

export async function probeVideo(file: Blob): Promise<VideoProbe> {
  const { input } = await open(file);
  try {
    const track = await input.getPrimaryVideoTrack();
    if (!track) throw new Error('media_decode_failed');
    if (!(await track.canDecode())) throw new Error('video_codec_unsupported');
    const duration = await input.computeDuration();
    return { duration, width: track.displayWidth, height: track.displayHeight };
  } finally {
    input.dispose();
  }
}

export async function filmstrip(
  file: Blob,
  duration: number,
  count: number,
  width: number,
  onframe: (index: number, frame: ImageBitmap) => void,
  signal?: AbortSignal,
): Promise<void> {
  const { mb, input } = await open(file);
  try {
    const track = await input.getPrimaryVideoTrack();
    if (!track) return;
    const sink = new mb.CanvasSink(track, { width });
    for (let i = 0; i < count; i++) {
      if (signal?.aborted) return;
      const wrapped = await sink.getCanvas(((i + 0.5) / count) * duration);
      if (wrapped && !signal?.aborted) onframe(i, await createImageBitmap(wrapped.canvas));
    }
  } catch {
    return;
  } finally {
    input.dispose();
  }
}

async function posterOf(blob: Blob, duration: number): Promise<{ poster: EncodedImage; posterThumb: EncodedImage }> {
  const { mb, input } = await open(blob);
  try {
    const track = await input.getPrimaryVideoTrack();
    if (!track) throw new Error('media_decode_failed');
    const sink = new mb.CanvasSink(track, { poolSize: 1 });
    const wrapped = await sink.getCanvas(posterTime(duration));
    if (!wrapped) throw new Error('media_decode_failed');
    const canvas = wrapped.canvas as OffscreenCanvas | HTMLCanvasElement;
    const png = canvas instanceof OffscreenCanvas ? await canvas.convertToBlob({ type: 'image/png' }) : await new Promise<Blob>((res, rej) => (canvas as HTMLCanvasElement).toBlob((b) => (b ? res(b) : rej(new Error('media_encode_failed'))), 'image/png'));
    const photo = await photoEncoder().encodePhoto(png, POSTER_DEFAULTS);
    return { poster: photo.full, posterThumb: photo.thumb };
  } finally {
    input.dispose();
  }
}

export async function transcodeVideo(
  file: File,
  window: Window,
  options: { limits?: MediaLimits; onprogress?: (fraction: number) => void; signal?: AbortSignal } = {},
): Promise<TranscodedVideo> {
  const limits = options.limits ?? DEFAULT_LIMITS;
  const { mb, input } = await open(file);
  try {
    const track = await input.getPrimaryVideoTrack();
    if (!track) throw new Error('media_decode_failed');
    const size = planVideoSize(track.displayWidth, track.displayHeight, limits);
    let rate = 0;
    try {
      rate = (await track.computePacketStats(120)).averagePacketRate;
    } catch {
      rate = 0;
    }
    for (const bitrate of bitrateLadder(limits.video_target_bitrate_bps)) {
      const target = new mb.BufferTarget();
      const output = new mb.Output({ format: new mb.Mp4OutputFormat({ fastStart: 'in-memory' }), target });
      const conversion = await mb.Conversion.init({
        input,
        output,
        trim: { start: window.start, end: window.end },
        video: {
          width: size.width,
          height: size.height,
          fit: 'contain',
          codec: 'avc',
          bitrate,
          keyFrameInterval: 2,
          forceTranscode: true,
          allowTransformationMetadata: false,
          ...(rate > limits.video_max_fps ? { frameRate: limits.video_max_fps } : {}),
        },
        audio: { discard: true },
        tags: () => ({}),
        showWarnings: false,
      });
      if (!conversion.isValid) throw new Error('video_codec_unsupported');
      conversion.onProgress = (p) => options.onprogress?.(p);
      const abort = () => void conversion.cancel();
      options.signal?.addEventListener('abort', abort, { once: true });
      try {
        await conversion.execute();
      } catch (e) {
        if (options.signal?.aborted) throw new DOMException('Encoding aborted', 'AbortError');
        throw e;
      } finally {
        options.signal?.removeEventListener('abort', abort);
      }
      const buffer = target.buffer;
      if (!buffer) throw new Error('media_encode_failed');
      const blob = new Blob([buffer], { type: 'video/mp4' });
      if (blob.size > limits.video_max_bytes) continue;
      const duration = window.end - window.start;
      const { poster, posterThumb } = await posterOf(blob, duration);
      return { blob, width: size.width, height: size.height, duration, poster, posterThumb };
    }
    throw new Error('media_too_large');
  } finally {
    input.dispose();
  }
}
