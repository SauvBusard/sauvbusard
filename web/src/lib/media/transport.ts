import { ApiError, apiUrl } from '../api';
import { authorizedFetch } from '../session/index.svelte';
import { readProblem } from '../session/problem';
import type { PhotoRecord, VideoRecord, MediaParent } from './types';

async function send<T>(path: string, init: RequestInit): Promise<{ status: number; body: T }> {
  let response: Response;
  try {
    response = await authorizedFetch(apiUrl(path), init);
  } catch (e) {
    if (e instanceof DOMException && e.name === 'AbortError') throw e;
    throw new ApiError(0, null);
  }
  if (!response.ok) {
    const error = new ApiError(response.status, await readProblem(response));
    const offset = response.headers.get('Upload-Offset');
    if (offset !== null) (error as ApiError & { uploadOffset?: number }).uploadOffset = Number(offset);
    throw error;
  }
  return { status: response.status, body: (await response.json()) as T };
}

function parentField(parent: MediaParent): [string, string] {
  return [parent.type === 'observation' ? 'observation_id' : 'nest_id', parent.id];
}

export async function uploadPhoto(
  parent: MediaParent,
  photo: { id: string; full: Uint8Array; thumb: Uint8Array },
  signal?: AbortSignal,
): Promise<PhotoRecord> {
  const form = new FormData();
  form.set('id', photo.id);
  form.set(...parentField(parent));
  form.set('file', new Blob([photo.full as BlobPart], { type: 'image/jpeg' }), `${photo.id}.jpg`);
  form.set('thumb', new Blob([photo.thumb as BlobPart], { type: 'image/jpeg' }), `${photo.id}-thumb.jpg`);
  return (await send<PhotoRecord>('/photos', { method: 'POST', body: form, signal })).body;
}

export async function sha256Hex(data: Blob): Promise<string> {
  const digest = await crypto.subtle.digest('SHA-256', await data.arrayBuffer());
  return [...new Uint8Array(digest)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

export interface VideoUploadInput {
  id: string;
  parent: MediaParent;
  file: Blob;
  poster: Uint8Array;
  posterThumb: Uint8Array;
}

export async function createVideoUpload(input: VideoUploadInput, signal?: AbortSignal): Promise<VideoRecord> {
  const form = new FormData();
  form.set('id', input.id);
  form.set(...parentField(input.parent));
  form.set('bytes', String(input.file.size));
  form.set('sha256', await sha256Hex(input.file));
  form.set('poster', new Blob([input.poster as BlobPart], { type: 'image/jpeg' }), 'poster.jpg');
  form.set('poster_thumb', new Blob([input.posterThumb as BlobPart], { type: 'image/jpeg' }), 'poster-thumb.jpg');
  return (await send<VideoRecord>('/videos', { method: 'POST', body: form, signal })).body;
}

export async function putVideoChunks(
  id: string,
  file: Blob,
  from: number,
  chunkBytes: number,
  onprogress: (sent: number) => void,
  signal?: AbortSignal,
): Promise<VideoRecord> {
  const total = file.size;
  let offset = from >= total && total > 0 ? Math.floor((total - 1) / chunkBytes) * chunkBytes : from;
  let last: VideoRecord | null = null;
  let resumes = 0;
  while (offset < total) {
    const end = Math.min(offset + chunkBytes, total);
    try {
      const { body } = await send<VideoRecord>(`/videos/${id}/content`, {
        method: 'PUT',
        headers: { 'Content-Type': 'application/octet-stream', 'Content-Range': `bytes ${offset}-${end - 1}/${total}` },
        body: file.slice(offset, end),
        signal,
      });
      last = body;
      offset = Math.max(end, body.received_bytes);
      onprogress(offset);
    } catch (e) {
      const resumable = e instanceof ApiError && e.code === 'upload_offset_mismatch';
      const next = (e as { uploadOffset?: number }).uploadOffset;
      if (!resumable || next === undefined || resumes++ >= 3) throw e;
      offset = next;
      onprogress(offset);
    }
  }
  if (!last) throw new ApiError(0, null);
  return last;
}

export async function uploadVideo(
  input: VideoUploadInput,
  chunkBytes: number,
  onprogress: (fraction: number) => void,
  signal?: AbortSignal,
): Promise<VideoRecord> {
  const record = await createVideoUpload(input, signal);
  if (record.status === 'ready') return record;
  return putVideoChunks(record.id, input.file, record.received_bytes, chunkBytes, (sent) => onprogress(sent / input.file.size), signal);
}

export async function deleteMedia(kind: 'photo' | 'video', id: string): Promise<void> {
  const response = await authorizedFetch(apiUrl(`/${kind}s/${id}`), { method: 'DELETE' });
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
}

export async function refreshVideo(id: string, signal?: AbortSignal): Promise<VideoRecord> {
  const response = await authorizedFetch(apiUrl(`/videos/${id}`), { signal });
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
  return (await response.json()) as VideoRecord;
}
