export type ToastTone = 'neutral' | 'success' | 'error';

export interface Toast {
  id: number;
  message: string;
  tone: ToastTone;
  undo?: () => void | Promise<void>;
  duration: number;
}

export const toasts = $state<{ items: Toast[] }>({ items: [] });

let seq = 0;

export function toast(message: string, options: { tone?: ToastTone; undo?: Toast['undo'] } = {}): number {
  const id = ++seq;
  const item: Toast = { id, message, tone: options.tone ?? 'neutral', undo: options.undo, duration: options.undo ? 10_000 : 6_000 };
  toasts.items = [...toasts.items, item].slice(-3);
  return id;
}

export function dismissToast(id: number): void {
  toasts.items = toasts.items.filter((t) => t.id !== id);
}
