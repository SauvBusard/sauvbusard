import { describe, expect, it } from 'vitest';
import { ApiError } from '../../lib/session/problem';
import { buildForm, feedbackError, FEEDBACK_TEXT, previewFeedback, previewRequest, sendFeedback, type FeedbackDraft } from './request';

const draft = (over: Partial<FeedbackDraft> = {}): FeedbackDraft => ({
  id: '0190f2a4-1b2c-7d3e-8f40-123456789abc',
  category: 'bug',
  description: '  La carte ne charge pas  ',
  steps: '',
  context: { platform: 'web', route: '/carte' },
  logs: '12:00:00.000 I GET /api/v1/me 200 3 ms',
  photos: [new Blob([new Uint8Array([0xff, 0xd8])], { type: 'image/jpeg' })],
  video: null,
  ...over,
});

describe('buildForm', () => {
  it('sends the contract fields', () => {
    const form = buildForm(draft());
    expect(form.get('surface')).toBe('site');
    expect(form.get('category')).toBe('bug');
    expect(form.get('description')).toBe('La carte ne charge pas');
    expect(form.get('steps')).toBeNull();
    expect(JSON.parse(form.get('context') as string)).toEqual({ platform: 'web', route: '/carte' });
    expect(form.get('logs')).toContain('/api/v1/me');
    expect(form.getAll('media')).toHaveLength(1);
    expect((form.get('media') as File).name).toBe('1.jpg');
  });

  it('omits the log when unticked and the media when removed', () => {
    const form = buildForm(draft({ logs: null, photos: [] }));
    expect(form.has('logs')).toBe(false);
    expect(form.has('media')).toBe(false);
  });

  it('caps photos and appends one video', () => {
    const p = new Blob(['x']);
    const form = buildForm(draft({ photos: [p, p, p, p], video: new Blob(['v'], { type: 'video/mp4' }), steps: '1. ouvrir' }));
    expect(form.getAll('media')).toHaveLength(4);
    expect(form.get('steps')).toBe('1. ouvrir');
  });
});

describe('feedbackError', () => {
  it('maps statuses to French messages', () => {
    expect(feedbackError(new ApiError(503, { code: 'feedback_unavailable' } as never))).toBe(FEEDBACK_TEXT.disabled);
    expect(feedbackError(new ApiError(429, { code: 'rate_limited' } as never))).toBe(FEEDBACK_TEXT.rateLimited);
    expect(feedbackError(new ApiError(413, { code: 'payload_too_large' } as never))).toBe(FEEDBACK_TEXT.tooLarge);
    expect(feedbackError(new ApiError(422, { code: 'video_too_long' } as never))).toBe(FEEDBACK_TEXT.refused);
    expect(feedbackError(new ApiError(422, { code: 'validation', errors: [{ field: 'description', message: 'required' }] } as never))).toBe('description : Champ obligatoire.');
    expect(feedbackError(new TypeError('x'))).toBe(FEEDBACK_TEXT.offline);
  });
});

describe('sendFeedback', () => {
  it('posts multipart and returns the reference', async () => {
    let seen: RequestInit | undefined;
    const out = await sendFeedback(draft(), async (_u, init) => {
      seen = init;
      return new Response(JSON.stringify({ reference: 42 }), { status: 201 });
    }, '/api/v1/feedback');
    expect(out.reference).toBe(42);
    expect(seen?.method).toBe('POST');
    expect(seen?.body).toBeInstanceOf(FormData);
  });

  it('throws an ApiError with the problem', async () => {
    const fetcher = async () => new Response(JSON.stringify({ code: 'rate_limited' }), { status: 429, headers: { 'content-type': 'application/problem+json' } });
    await expect(sendFeedback(draft(), fetcher, '/x')).rejects.toMatchObject({ status: 429, code: 'rate_limited' });
  });
});

describe('preview', () => {
  it('describes the issue without the media bytes', () => {
    const v = new Blob(['v'], { type: 'video/mp4' });
    expect(previewRequest(draft({ video: v, steps: ' 1. ouvrir ' }))).toEqual({
      surface: 'site',
      category: 'bug',
      description: 'La carte ne charge pas',
      steps: '1. ouvrir',
      context: { platform: 'web', route: '/carte' },
      logs: '12:00:00.000 I GET /api/v1/me 200 3 ms',
      screenshot: false,
      attachments: 2,
    });
    const bare = previewRequest(draft({ logs: null, photos: [] }));
    expect('logs' in bare).toBe(false);
    expect('steps' in bare).toBe(false);
    expect(bare.attachments).toBe(0);
  });

  it('posts JSON and returns the public text', async () => {
    let seen: RequestInit | undefined;
    const out = await previewFeedback(draft(), async (_u, init) => {
      seen = init;
      return new Response(JSON.stringify({ title: '[site] Bug : La carte', body: '## Description', labels: ['feedback', 'bug', 'site'] }), { status: 200 });
    }, '/api/v1/feedback/preview');
    expect(out.labels).toEqual(['feedback', 'bug', 'site']);
    expect(JSON.parse(seen!.body as string).screenshot).toBe(false);
  });
});
