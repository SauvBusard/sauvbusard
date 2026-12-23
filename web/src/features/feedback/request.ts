import { ApiError, fieldMessage, messageFor, readProblem } from '../../lib/session/problem';
import type { FeedbackContext } from './context';

export type FeedbackCategory = 'bug' | 'idea' | 'question';

export const CATEGORIES: { value: FeedbackCategory; label: string }[] = [
  { value: 'bug', label: 'Bug' },
  { value: 'idea', label: 'Idée ou amélioration' },
  { value: 'question', label: 'Question' },
];

export const MAX_DESCRIPTION = 5000;
export const MAX_STEPS = 2000;
export const MAX_PHOTOS = 3;
export const MAX_VIDEO_BYTES = 16_777_216;

export interface FeedbackDraft {
  id: string;
  category: FeedbackCategory;
  description: string;
  steps: string;
  context: FeedbackContext;
  logs: string | null;
  photos: Blob[];
  video: Blob | null;
}

export interface FeedbackCreated {
  reference: number;
  url?: string;
}

export interface FeedbackPreview {
  title: string;
  body: string;
  labels: string[];
}

export function previewRequest(d: FeedbackDraft) {
  return {
    surface: 'site' as const,
    category: d.category,
    description: d.description.trim(),
    ...(d.steps.trim() ? { steps: d.steps.trim() } : {}),
    context: d.context,
    ...(d.logs ? { logs: d.logs } : {}),
    screenshot: false,
    attachments: Math.min(d.photos.length, MAX_PHOTOS) + (d.video ? 1 : 0),
  };
}

export function buildForm(d: FeedbackDraft): FormData {
  const form = new FormData();
  form.set('id', d.id);
  form.set('surface', 'site');
  form.set('category', d.category);
  form.set('description', d.description.trim());
  if (d.steps.trim()) form.set('steps', d.steps.trim());
  form.set('context', JSON.stringify(d.context));
  if (d.logs) form.set('logs', d.logs);
  d.photos.slice(0, MAX_PHOTOS).forEach((p, i) => form.append('media', p, `${i + 1}.jpg`));
  if (d.video) form.append('media', d.video, 'video.mp4');
  return form;
}

export const FEEDBACK_TEXT = {
  disabled: 'L’envoi de retours n’est pas activé sur ce serveur.',
  rateLimited: 'Trop de retours envoyés : réessayez plus tard.',
  tooLarge: 'Envoi trop volumineux : retirez une photo ou la vidéo.',
  refused: 'Média refusé : choisissez une autre photo ou une vidéo MP4 de 30 s au plus.',
  offline: 'Pas de connexion au serveur. Réessayez quand le réseau revient.',
  thanks: (reference: number) => `Merci ! Retour n° ${reference} envoyé.`,
  public: 'Ce retour sera publié publiquement sur GitHub (sans votre pseudonyme ni positions). Les photos et vidéos jointes seront vérifiées par un administrateur avant publication.',
  mediaReview: 'Les photos et vidéos jointes seront vérifiées par un administrateur avant publication.',
};

const MEDIA_CODES = /^(media_|video_)/;

export function feedbackError(error: unknown): string {
  if (!(error instanceof ApiError)) return FEEDBACK_TEXT.offline;
  if (error.status === 503 || error.code === 'feedback_unavailable') return FEEDBACK_TEXT.disabled;
  if (error.status === 429) return FEEDBACK_TEXT.rateLimited;
  if (error.status === 413) return FEEDBACK_TEXT.tooLarge;
  if (MEDIA_CODES.test(error.code)) return FEEDBACK_TEXT.refused;
  if (error.status === 422) {
    const first = error.problem?.errors?.[0];
    return first ? `${first.field} : ${fieldMessage(first.message)}` : messageFor(422, error.code);
  }
  if (error.status === 0) return FEEDBACK_TEXT.offline;
  return error.message;
}

export async function previewFeedback(
  draft: FeedbackDraft,
  fetcher: (input: string, init?: RequestInit) => Promise<Response>,
  url: string,
  signal?: AbortSignal,
): Promise<FeedbackPreview> {
  let response: Response;
  try {
    response = await fetcher(url, {
      method: 'POST',
      body: JSON.stringify(previewRequest(draft)),
      headers: { Accept: 'application/json', 'Content-Type': 'application/json' },
      signal,
    });
  } catch (e) {
    if (e instanceof DOMException && e.name === 'AbortError') throw e;
    throw new ApiError(0, null);
  }
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
  return (await response.json()) as FeedbackPreview;
}

export async function sendFeedback(
  draft: FeedbackDraft,
  fetcher: (input: string, init?: RequestInit) => Promise<Response>,
  url: string,
): Promise<FeedbackCreated> {
  let response: Response;
  try {
    response = await fetcher(url, { method: 'POST', body: buildForm(draft), headers: { Accept: 'application/json' } });
  } catch {
    throw new ApiError(0, null);
  }
  if (!response.ok) throw new ApiError(response.status, await readProblem(response));
  return (await response.json()) as FeedbackCreated;
}
