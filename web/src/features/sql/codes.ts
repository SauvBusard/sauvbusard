import type { Completion, CompletionContext, CompletionResult } from '@codemirror/autocomplete';

export type CodeLists = Record<string, Record<string, string>>;

const LIST_OF_COLUMN: Record<string, string> = {
  species: 'species',
  sex: 'sex',
  tag_status: 'tag_status',
  status: 'nest_status',
  nest_type: 'nest_type',
  sheet_type: 'sheet_type',
  habitat: 'habitat',
  protection_method: 'protection_method',
  farmer_agreement: 'farmer_agreement',
  male_identity: 'adult_identity',
  female_identity: 'adult_identity',
};

export interface CodeContext {
  column: string;
  list: string;
  quoted: boolean;
  from: number;
}

const COMPARISON = /([A-Za-z_][\w]*)\s*(?:=|<>|!=|(?:NOT\s+)?IN\s*\([^)]*?)\s*('?)([\w.-]*)$/i;

export function codeContext(before: string): CodeContext | null {
  const match = COMPARISON.exec(before);
  if (!match) return null;
  const column = match[1]!.toLowerCase();
  const list = LIST_OF_COLUMN[column];
  if (!list) return null;
  const typed = match[3]!;
  return { column, list, quoted: match[2] === "'", from: before.length - typed.length };
}

export function codeCompletions(lists: CodeLists, ctx: CodeContext): Completion[] {
  const codes = lists[ctx.list] ?? (ctx.column === 'sex' ? lists.chick_sex : undefined) ?? {};
  return Object.entries(codes).map(([code, label]) => ({
    label: code,
    detail: label,
    type: 'enum',
    boost: 99,
    apply: ctx.quoted ? code : `'${code}'`,
  }));
}

const WINDOW = 200;

export function codeSource(getLists: () => CodeLists | undefined) {
  return (context: CompletionContext): CompletionResult | null => {
    const lists = getLists();
    if (!lists) return null;
    const base = Math.max(0, context.pos - WINDOW);
    const ctx = codeContext(context.state.doc.sliceString(base, context.pos));
    if (!ctx) return null;
    const options = codeCompletions(lists, ctx);
    if (!options.length) return null;
    return { from: base + ctx.from, options, validFor: /^[\w.-]*$/ };
  };
}
