import { basicSetup, EditorView } from 'codemirror';
import { PostgreSQL, sql, type SQLNamespace } from '@codemirror/lang-sql';
import { acceptCompletion, autocompletion } from '@codemirror/autocomplete';
import { toggleComment } from '@codemirror/commands';
import { setDiagnostics } from '@codemirror/lint';
import { Compartment, EditorState, Prec } from '@codemirror/state';
import { keymap } from '@codemirror/view';
import type { CompletionNode } from '../../lib/opendata/sqlTools';
import { codeSource, type CodeLists } from './codes';

export interface EditorOptions {
  parent: HTMLElement;
  doc: string;
  schema: Record<string, CompletionNode>;
  dark: boolean;
  codes: () => CodeLists | undefined;
  onChange: (doc: string) => void;
  onRun: (selectionOnly: boolean) => void;
}

export interface EditorHandle {
  value(): string;
  setValue(text: string): void;
  selection(): string;
  insert(text: string): void;
  markError(from: number, to: number, message?: string): void;
  setSchema(schema: Record<string, CompletionNode>): void;
  setDark(dark: boolean): void;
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
  '.cm-lintRange-error': { backgroundImage: 'none', textDecoration: 'underline wavy var(--danger)', textDecorationThickness: '2px', backgroundColor: 'color-mix(in srgb, var(--danger) 14%, transparent)' },
  '.cm-searchMatch': { backgroundColor: 'color-mix(in srgb, var(--accent) 40%, transparent)' },
});

function sqlSupport(schema: Record<string, CompletionNode>) {
  return sql({ dialect: PostgreSQL, schema: schema as unknown as SQLNamespace, upperCaseKeywords: true });
}

export function createEditor(options: EditorOptions): EditorHandle {
  const language = new Compartment();
  const flag = (options.parent.closest('[data-testid]') as HTMLElement | null) ?? options.parent;
  const codes = [{ autocomplete: codeSource(options.codes) }];
  const darkness = new Compartment();
  const view: EditorView = new EditorView({
    parent: options.parent,
    doc: options.doc,
    extensions: [
      Prec.highest(
        keymap.of([
          { key: 'Mod-Enter', run: () => (options.onRun(false), true) },
          { key: 'Shift-Mod-Enter', run: () => (options.onRun(true), true) },
          { key: 'Mod-/', run: toggleComment },
          { key: 'Enter', run: acceptCompletion },
          { key: 'Tab', run: acceptCompletion },
        ]),
      ),
      basicSetup,
      autocompletion({ interactionDelay: 0 }),
      language.of(sqlSupport(options.schema)),
      EditorState.languageData.of(() => codes),
      darkness.of(EditorView.darkTheme.of(options.dark)),
      theme,
      EditorView.contentAttributes.of({ 'aria-label': 'Requête SQL', spellcheck: 'false' }),
      EditorView.updateListener.of((u) => {
        if (!u.docChanged) return;
        if (flag.dataset.errorPos) {
          delete flag.dataset.errorPos;
          queueMicrotask(() => view.dispatch(setDiagnostics(view.state, [])));
        }
        options.onChange(u.state.doc.toString());
      }),
    ],
  });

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
    markError(from, to, message = 'Erreur de syntaxe') {
      const end = view.state.doc.length;
      const start = Math.min(from, end);
      flag.dataset.errorPos = `${from}-${to}`;
      view.dispatch(setDiagnostics(view.state, [{ from: start, to: Math.min(Math.max(to, start + 1), end), severity: 'error', message }]));
    },
    clearError() {
      if (!flag.dataset.errorPos) return;
      delete flag.dataset.errorPos;
      view.dispatch(setDiagnostics(view.state, []));
    },
    setSchema(schema) {
      view.dispatch({ effects: language.reconfigure(sqlSupport(schema)) });
    },
    setDark(dark) {
      view.dispatch({ effects: darkness.reconfigure(EditorView.darkTheme.of(dark)) });
    },
    focus: () => view.focus(),
    destroy: () => view.destroy(),
  };
}
