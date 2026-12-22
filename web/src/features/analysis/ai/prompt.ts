const CLOSING = '=== FIN DU GUIDE ===';

function header(snapshotDate: string | null): string {
  const date = snapshotDate ? `Date du snapshot (generated_at du manifeste) : ${snapshotDate}.` : 'Date du snapshot : lis generated_at dans manifest.json.';
  return `Tu es un assistant SQL (DuckDB) pour les données de suivi des busards SauvBusard. Réponds en français et montre toujours la requête. Lis le guide ci-dessous avant d'écrire du SQL.\n${date}`;
}

export function contextPrompt(guide: string, snapshotDate: string | null, question: string): string {
  return `${header(snapshotDate)}\n\n=== GUIDE ===\n${guide.trim()}\n${CLOSING}\n\nMa question : ${question.trim() || '(à compléter)'}\n`;
}

export function errorPrompt(guide: string, snapshotDate: string | null, sql: string, error: string): string {
  return `${header(snapshotDate)}\n\n=== GUIDE ===\n${guide.trim()}\n${CLOSING}\n\nMa requête DuckDB a échoué. Explique l'erreur et propose une requête corrigée.\n\nRequête :\n\`\`\`sql\n${sql.trim()}\n\`\`\`\n\nMessage d'erreur DuckDB :\n${error.trim()}\n`;
}

export const AI_NOTICE =
  'Ne collez jamais de lignes de résultat ni de localisation de nid dans un assistant IA : seuls le guide, votre question, la requête et le message d’erreur sont copiés.';

export function openInSqlHref(sql: string): string {
  return `/sql#q=${encodeURIComponent(sql)}`;
}
