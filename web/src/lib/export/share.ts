export function encodeQuery(sql: string): string {
  return `#q=${encodeURIComponent(sql)}`;
}

export function decodeQuery(hash: string): string | null {
  const match = /^#?q=(.*)$/s.exec(hash);
  if (!match) return null;
  try {
    return decodeURIComponent(match[1]!);
  } catch {
    return null;
  }
}
