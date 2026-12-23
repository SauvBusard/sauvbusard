export const GRID = {
  root: 'grid',
  rowcount: 'grid.rowcount',
  empty: 'grid.empty',
  error: 'grid.error',
  loading: 'grid.loading',
  header: (key: string) => `grid.header.${key}`,
  row: (id: string) => `grid.row.${id}`,
  cell: (id: string, key: string) => `grid.cell.${id}.${key}`,
  editor: 'grid.editor',
  editorError: 'grid.editor.error',
  selectAll: 'grid.select_all',
  check: (id: string) => `grid.check.${id}`,
  columns: 'grid.columns',
  columnOption: (key: string) => `grid.columns.option.${key}`,
  columnsReset: 'grid.columns.reset',
  columnsShowAll: 'grid.columns.show_all',
  hiddenCue: 'grid.hidden_cue',
  density: 'grid.density',
  densityOption: (d: 'compact' | 'standard' | 'comfortable') => `grid.density.${d}`,
  exportCsv: 'grid.export_csv',
  resize: (key: string) => `grid.resize.${key}`,
} as const;

export const FILTERS = {
  bar: 'filters.bar',
  add: 'filters.add',
  chip: (key: string) => `filters.chip.${key}`,
  chipRemove: (key: string) => `filters.chip.${key}.remove`,
  option: (code: string) => `filters.option.${code}`,
  clear: 'filters.clear',
  text: 'filters.text',
  year: 'filters.year',
  region: 'filters.region',
  departement: 'filters.departement',
  more: 'filters.more',
  count: 'filters.count',
} as const;

export const VIEWS = {
  menu: 'views.menu',
  item: (id: string) => `views.item.${id}`,
  save: 'views.save',
  name: 'views.name',
  pinned: 'views.pinned',
  confirm: 'views.confirm',
  remove: (id: string) => `views.remove.${id}`,
  dialog: 'views.dialog',
} as const;

export const BATCH_EDIT = {
  dialog: 'batch_edit.dialog',
  field: 'batch_edit.field',
  value: 'batch_edit.value',
  preview: 'batch_edit.preview',
  apply: 'batch_edit.apply',
  results: 'batch_edit.results',
} as const;

export const ACTIONS = {
  bar: 'ws.actions',
  count: 'ws.selection.count',
  editField: 'ws.actions.edit_field',
  transition: 'ws.actions.transition',
  trash: 'ws.actions.trash',
  enableMfa: 'ws.actions.enable_mfa',
  exportCsv: 'ws.actions.export_csv',
  clear: 'ws.actions.clear',
} as const;

export const BATCH_TRANSITION = {
  dialog: 'batch_transition.dialog',
  option: (code: string) => `batch_transition.option.${code}`,
  note: 'batch_transition.note',
  apply: 'batch_transition.apply',
} as const;
