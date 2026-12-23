export type TourCommand = 'next' | 'prev' | 'close';

export interface KeyLike {
  key: string;
  ctrlKey: boolean;
  metaKey: boolean;
  altKey: boolean;
  shiftKey: boolean;
}

export interface FocusContext {
  inPopover: boolean;
  onControl: boolean;
  typing: boolean;
  arrowConsumer: boolean;
  modalOpen: boolean;
  idle: boolean;
}

export function commandFor(e: KeyLike, f: FocusContext): TourCommand | null {
  if (f.modalOpen || e.ctrlKey || e.metaKey || e.altKey) return null;
  if (e.key === 'Escape') return f.typing && !f.inPopover ? null : 'close';
  if (e.key === 'ArrowRight' || e.key === 'ArrowLeft') {
    if (e.shiftKey) return null;
    if (f.inPopover || f.idle || (!f.typing && !f.arrowConsumer)) return e.key === 'ArrowRight' ? 'next' : 'prev';
    return null;
  }
  if (e.key === 'Enter' && !e.shiftKey) {
    if (f.inPopover && !f.onControl) return 'next';
    if (f.idle) return 'next';
  }
  return null;
}

const ARROW_ROLES = new Set(['radio', 'radiogroup', 'tab', 'tablist', 'slider', 'menu', 'menuitem', 'menubar', 'option', 'listbox', 'grid', 'gridcell', 'row', 'tree', 'treeitem', 'combobox', 'separator', 'spinbutton']);

export function consumesArrows(el: Element | null): boolean {
  for (let node: Element | null = el; node; node = node.parentElement) {
    const role = node.getAttribute('role');
    if (role && ARROW_ROLES.has(role)) return true;
    if (node.classList.contains('maplibregl-canvas') || node.classList.contains('cm-editor')) return true;
    const tag = node.tagName;
    if (tag === 'INPUT' || tag === 'TEXTAREA' || tag === 'SELECT') return true;
    if (tag === 'DIALOG' || tag === 'MAIN' || tag === 'BODY') return false;
  }
  return false;
}
