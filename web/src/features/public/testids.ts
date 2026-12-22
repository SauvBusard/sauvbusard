export const TID = {
  home: {
    screen: 'home.screen',
    explore: 'home.explore',
    workspace: 'home.workspace',
    map: 'home.map',
    snapshotDate: 'home.snapshot_date',
    tile: (key: 'observations' | 'nests_followed' | 'nests_success' | 'fledged_total') => `home.tile.${key}`,
    login: 'home.login',
  },
  legal: {
    footer: 'legal.footer',
    footerContact: 'legal.footer.contact',
    footerPartnerLogo: 'legal.footer.partner_logo',
    rulesScreen: 'legal.rules.screen',
    rulesList: 'legal.rules.list',
    rulesVersion: 'legal.rules.version',
    privacyScreen: 'legal.privacy.screen',
    aboutScreen: 'legal.about.screen',
  },
} as const;
