export const TID = {
  nav: { media: 'sidebar.item.media' },
  screen: 'library.screen',
  grid: 'library.grid',
  empty: 'library.empty',
  count: 'library.count',
  filter: {
    mine: 'library.filter.mine',
    species: 'library.filter.species',
    type: 'library.filter.type',
    from: 'library.filter.from',
    to: 'library.filter.to',
    clear: 'library.filter.clear',
  },
  item: (id: string) => `library.item.${id}`,
  select: (id: string) => `library.select.${id}`,
  trash: 'library.trash',
  panel: 'library.panel',
} as const;
