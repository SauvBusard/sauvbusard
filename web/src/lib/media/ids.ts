export const UP = {
  dropzone: 'upload.dropzone',
  limit: 'upload.limit',
  notice: 'upload.notice',
  videoUnsupported: 'upload.video_unsupported',
  add: 'upload.add',
  item: (i: number) => `upload.item.${i}`,
  status: (i: number) => `upload.item.${i}.status`,
  error: (i: number) => `upload.item.${i}.error`,
  blur: (i: number) => `upload.item.${i}.blur_warning`,
  duration: (i: number) => `upload.item.${i}.duration`,
  retouch: (i: number) => `upload.item.${i}.retouch`,
  remove: (i: number) => `upload.item.${i}.remove`,
  retry: (i: number) => `upload.item.${i}.retry`,
  progress: (i: number) => `upload.item.${i}.progress`,
  video: {
    trim: 'upload.video.trim',
    start: 'upload.video.start',
    transcode: 'upload.video.transcode',
    preview: 'upload.video.preview',
  },
} as const;

export const ED = {
  screen: 'editor.screen',
  rotate: 'editor.rotate',
  rotateBack: 'editor.rotate_back',
  crop: 'editor.crop',
  brightness: 'editor.brightness',
  reset: 'editor.reset',
  cancel: 'editor.cancel',
  done: 'editor.done',
  preview: 'editor.preview',
} as const;
