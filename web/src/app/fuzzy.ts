export function fold(text: string): string {
  return text.normalize('NFD').replace(/\p{Diacritic}/gu, '').toLowerCase();
}

export function fuzzyScore(query: string, label: string): number {
  const q = fold(query.trim());
  if (!q) return 1;
  const l = fold(label);
  if (l.startsWith(q)) return 3;
  const words = l.split(/[\s'’›·-]+/).filter(Boolean);
  if (words.some((w) => w.startsWith(q))) return 2.5;
  if (l.includes(q)) return 2;
  const initials = words.map((w) => w[0]).join('');
  if (initials.startsWith(q)) return 1.5;
  let i = 0;
  for (const ch of l) if (ch === q[i]) i++;
  return i === q.length ? 1 : 0;
}

export function fuzzyFilter<T>(query: string, items: T[], label: (item: T) => string): T[] {
  return items
    .map((item, index) => ({ item, index, score: fuzzyScore(query, label(item)) }))
    .filter((e) => e.score > 0)
    .sort((a, b) => b.score - a.score || a.index - b.index)
    .map((e) => e.item);
}
