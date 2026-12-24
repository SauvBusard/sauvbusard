import { config } from '../../app/config';
import type { FeedbackContext } from './context';
import { sanitizeLine, sanitizeText } from './sanitize';

export type FeedbackCategory = 'bug' | 'idea';

export const CATEGORIES: { value: FeedbackCategory; label: string }[] = [
  { value: 'bug', label: 'Bug' },
  { value: 'idea', label: 'Idée ou amélioration' },
];

const LABEL: Record<FeedbackCategory, string> = { bug: 'bug', idea: 'enhancement' };
const TITLE: Record<FeedbackCategory, string> = { bug: 'Bug', idea: 'Idée ou amélioration' };

export const MAX_DESCRIPTION = 5000;
export const MAX_STEPS = 2000;
export const MAX_URL_CHARS = 6000;
export const MAX_TITLE_CHARS = 80;

export const PUBLIC_NOTICE =
  'Vous allez quitter le site : le ticket s’ouvre sur GitHub, prérempli, et vous l’envoyez avec votre propre compte GitHub. Il sera public. N’y mettez ni noms, ni lieux précis, ni position de nid. Les photos ou vidéos se joignent sur GitHub : elles ne doivent pas permettre de localiser un nid.';

export interface FeedbackDraft {
  category: FeedbackCategory;
  description: string;
  steps: string;
  context: FeedbackContext;
  names?: readonly string[];
}

function clip(text: string, max: number): string {
  const chars = Array.from(text);
  return chars.length <= max ? text : `${chars.slice(0, max - 1).join('')}…`;
}

function body(d: FeedbackDraft, description: string, steps: string): string {
  const c = d.context;
  return [
    `## Description\n\n${description}`,
    ...(steps ? [`## Étapes pour reproduire\n\n${steps}`] : []),
    `## Contexte technique\n\n- Type : ${d.category}\n- Version : ${c.version}\n- Plateforme : ${c.platform} ${c.os}\n- Écran : ${c.screen}\n`,
  ].join('\n\n');
}

function url(d: FeedbackDraft, title: string, text: string): string {
  const params = new URLSearchParams({ title: `[site] ${TITLE[d.category]} : ${title}`, body: text, labels: `feedback,${LABEL[d.category]},site` });
  return `${config.codeUrl}/issues/new?${params.toString()}`;
}

export function issueUrl(d: FeedbackDraft): string {
  let description = sanitizeText(d.description, d.names).trim();
  let steps = sanitizeText(d.steps, d.names).trim();
  const title = clip(sanitizeLine(description.split('\n')[0] ?? '', d.names), MAX_TITLE_CHARS);
  let out = url(d, title, body(d, description, steps));
  while (out.length > MAX_URL_CHARS) {
    if (steps) steps = Array.from(steps).length > 200 ? clip(steps, Math.floor(Array.from(steps).length / 2)) : '';
    else description = clip(description, Math.floor((Array.from(description).length * 3) / 4));
    out = url(d, title, body(d, description, steps));
  }
  return out;
}
