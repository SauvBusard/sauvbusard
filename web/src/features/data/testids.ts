export const TID = {
  nav: 'sidebar.item.data',
  data: {
    screen: 'data.screen',
    download: (file: string) => `data.download.${file}`,
    dictionary: 'data.dictionary',
  },
} as const;
