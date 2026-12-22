export const TID = {
  nav: 'sidebar.item.trash',
  screen: 'trash.screen',
  empty: 'trash.empty',
  emptyState: 'trash.empty_state',
  restoreSelected: 'trash.restore_selected',
  purgeSelected: 'trash.purge_selected',
  row: (id: string) => `trash.row.${id}`,
  children: (id: string) => `trash.row.${id}.children`,
  daysLeft: (id: string) => `trash.row.${id}.days_left`,
  restore: (id: string) => `trash.restore.${id}`,
  purge: (id: string) => `trash.purge.${id}`,
} as const;
