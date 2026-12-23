export const TID = {
  nav: 'sidebar.item.ai_help',
  screen: 'ai.screen',
  snapshotDate: 'ai.snapshot_date',
  privacy: 'ai.privacy_notice',
  copyGuide: 'ai.copy_guide',
  question: 'ai.question',
  copyContext: 'ai.copy_context',
  openSql: 'ai.open_sql',
  schema: 'ai.schema',
  table: (name: string) => `ai.table.${name}`,
  examples: 'ai.examples',
  example: (id: string) => `ai.example.${id}`,
  exampleCopy: (id: string) => `ai.example.${id}.copy`,
  exampleOpen: (id: string) => `ai.example.${id}.open`,
  link: (file: string) => `ai.link.${file}`,
  mcp: 'ai.mcp',
  mcpPending: 'ai.mcp.pending',
  mcpToken: 'ai.mcp.token',
  mcpTabs: 'ai.mcp.tabs',
  mcpSetup: (i: number) => `ai.mcp.setup.${i}`,
  mcpCopy: (i: number) => `ai.mcp.setup.${i}.copy`,
  error: 'ai.error',
} as const;

export const SQL_AI = {
  help: 'sql.ai_help',
  copyError: 'sql.ai_copy_error',
} as const;
