export const TID = {
  help: (id: string) => `glossary.help.${id}`,
  popover: 'glossary.popover',
  popoverOpen: 'glossary.popover.open',
  screen: 'glossary.screen',
  search: 'glossary.search',
  entry: (id: string) => `glossary.entry.${id}`,
  empty: 'glossary.empty',
} as const;
