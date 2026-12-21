import { basicSetup, EditorView } from 'codemirror';
import { PostgreSQL, sql, type SQLNamespace } from '@codemirror/lang-sql';
import type { CompletionNode } from '../../lib/opendata/sqlTools';

export interface EditorOptions {
  parent: HTMLElement;
  doc: string;
  schema: Record<string, CompletionNode>;
  dark: boolean;
  onChange: (doc: string) => void;
  onRun: (selectionOnly: boolean) => void;
}

export interface EditorHandle {
  value(): string;
  setValue(text: string): void;
  selection(): string;
  insert(text: string): void;
  markError(from: number, to: number): void;
  clearError(): void;
  focus(): void;
  destroy(): void;
}

const theme = EditorView.theme({
  '&': { height: '100%', color: 'var(--text)', backgroundColor: 'var(--surface)', fontSize: '13px' },
  '.cm-scroller': { fontFamily: 'var(--font-mono)', lineHeight: '1.55' },
  '.cm-content': { caretColor: 'var(--text)', padding: '8px 0' },
  '.cm-gutters': { backgroundColor: 'var(--surface-muted)', color: 'var(--text-muted)', border: 'none', borderRight: '1px solid var(--border)' },
  '.cm-activeLine': { backgroundColor: 'var(--hover)' },
  '.cm-activeLineGutter': { backgroundColor: 'var(--hover)', color: 'var(--text)' },
  '&.cm-focused': { outline: '2px solid var(--focus)', outlineOffset: '-2px' },
  '&.cm-focused .cm-selectionBackground, .cm-selectionBackground, .cm-content ::selection': { backgroundColor: 'color-mix(in srgb, var(--focus) 28%, transparent)' },
  '.cm-tooltip': { border: '1px solid var(--border)', backgroundColor: 'var(--surface)', color: 'var(--text)', borderRadius: '6px', boxShadow: 'var(--shadow-3)' },
  '.cm-tooltip.cm-tooltip-autocomplete > ul': { fontFamily: 'var(--font-mono)', fontSize: '12px', maxHeight: '240px' },
  '.cm-tooltip-autocomplete ul li[aria-selected]': { backgroundColor: 'var(--surface-selected)', color: 'var(--text)' },
  '.cm-completionDetail': { color: 'var(--text-muted)', fontStyle: 'normal', marginLeft: '12px' },
  '.cm-completionInfo': { fontFamily: 'var(--font-sans)', fontSize: '12px', maxWidth: '280px' },
  '.cm-panels': { backgroundColor: 'var(--surface-muted)', color: 'var(--text)' },
  '.cm-searchMatch': { backgroundColor: 'color-mix(in srgb, var(--accent) 40%, transparent)' },
});

const HIGHLIGHT_CSS = '::highlight(sql-error){text-decoration:underline wavy var(--danger);text-decoration-thickness:2px;background:color-mix(in srgb,var(--danger) 14%,transparent)}';

function ensureHighlightStyle(): void {
  if (document.getElementById('sql-error-highlight')) return;
  const style = document.createElement('style');
  style.id = 'sql-error-highlight';
  style.textContent = HIGHLIGHT_CSS;
  document.head.appendChild(style);
}

function toggleComment(view: EditorView): void {
  const { state } = view;
  const lines = new Set<number>();
  for (const range of state.selection.ranges) {
    const first = state.doc.lineAt(range.from).number;
    const last = state.doc.lineAt(range.to).number;
    for (let n = first; n <= last; n++) lines.add(n);
  }
  const all = [...lines].map((n) => state.doc.line(n)).filter((l) => l.text.trim() !== '');
  const commented = all.length > 0 && all.every((l) => /^\s*--/.test(l.text));
  const changes = all.map((l) => {
    if (commented) {
      const m = /^(\s*)-- ?/.exec(l.text)!;
      return { from: l.from + m[1]!.length, to: l.from + m[0].length, insert: '' };
    }
    return { from: l.from, insert: '-- ' };
  });
  view.dispatch({ changes });
}

export function createEditor(options: EditorOptions): EditorHandle {
  ensureHighlightStyle();
  const namespace = options.schema as unknown as SQLNamespace;
  const view = new EditorView({
    parent: options.parent,
    doc: options.doc,
    extensions: [
      basicSetup,
      sql({ dialect: PostgreSQL, schema: namespace, upperCaseKeywords: true }),
      EditorView.darkTheme.of(options.dark),
      theme,
      EditorView.contentAttributes.of({ 'aria-label': 'Requête SQL', spellcheck: 'false' }),
      EditorView.updateListener.of((u) => {
        if (u.docChanged) {
          clearHighlight();
          options.onChange(u.state.doc.toString());
        }
      }),
    ],
  });

  const onKeydown = (event: KeyboardEvent) => {
    const mod = event.ctrlKey || event.metaKey;
    if (mod && event.key === 'Enter') {
      event.preventDefault();
      event.stopPropagation();
      options.onRun(event.shiftKey);
    } else if (mod && event.key === '/') {
      event.preventDefault();
      event.stopPropagation();
      toggleComment(view);
    }
  };
  options.parent.addEventListener('keydown', onKeydown, true);

  const registry = typeof CSS !== 'undefined' && 'highlights' in CSS ? (CSS.highlights as Map<string, unknown>) : null;

  function clearHighlight(): void {
    registry?.delete('sql-error');
    delete options.parent.dataset.errorPos;
  }

  return {
    value: () => view.state.doc.toString(),
    setValue(text) {
      view.dispatch({ changes: { from: 0, to: view.state.doc.length, insert: text } });
    },
    selection() {
      const { from, to } = view.state.selection.main;
      return from === to ? '' : view.state.sliceDoc(from, to);
    },
    insert(text) {
      const { from, to } = view.state.selection.main;
      view.dispatch({ changes: { from, to, insert: text }, selection: { anchor: from + text.length } });
      view.focus();
    },
    markError(from, to) {
      options.parent.dataset.errorPos = `${from}-${to}`;
      if (!registry) return;
      try {
        const start = view.domAtPos(Math.min(from, view.state.doc.length));
        const end = view.domAtPos(Math.min(Math.max(to, from + 1), view.state.doc.length));
        const range = new Range();
        range.setStart(start.node, start.offset);
        range.setEnd(end.node, end.offset);
        registry.set('sql-error', new Highlight(range));
      } catch {
        return;
      }
    },
    clearError: clearHighlight,
    focus: () => view.focus(),
    destroy() {
      options.parent.removeEventListener('keydown', onKeydown, true);
      clearHighlight();
      view.destroy();
    },
  };
}
