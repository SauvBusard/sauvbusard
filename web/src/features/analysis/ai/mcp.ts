import { MCP_CLIENTS, MCP_VERSION } from './mcp.gen';

export const MCP_RELEASE = `mcp-v${MCP_VERSION}`;

export const MCP_RELEASED = false;

export interface McpSetup {
  id: string;
  name: string;
  format: string;
  path: string;
  config: string;
}

export const MCP_SETUPS: McpSetup[] = MCP_CLIENTS.map(({ snippet, ...client }) => ({ ...client, config: snippet }));
