export const TAG_STATUS = [
  { code: 'no', label: 'Non marqué', short: ['Non'] },
  { code: 'unread', label: 'Marque non lue', short: ['Non lu', 'Non lue'] },
  { code: 'read', label: 'Marque lue', short: ['Lu', 'Lue'] },
  { code: 'undefined', label: 'Indéterminé', short: ['Non défini', 'Indéfini'] },
] as const;

export const TAG_STATUS_LABELS: Record<string, string> = Object.fromEntries(TAG_STATUS.map((s) => [s.code, s.label]));

export const TAG_STATUS_SHORT: Record<string, string[]> = Object.fromEntries(TAG_STATUS.map((s) => [s.code, [...s.short]]));

export const TAG_STATUS_HELP = TAG_STATUS.map((s) => `${s.label} (${s.short[0]})`).join(', ');
