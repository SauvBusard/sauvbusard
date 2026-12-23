export const VOLUNTEER_ID_LABEL = 'N° d’intervenant national';
export const VOLUNTEER_ID_HELP = 'Facultatif. Votre numéro dans la liste nationale des intervenants du suivi des busards, repris dans l’export au format national (Excel).';

export function volunteerIdError(value: string): string | null {
  const v = value.trim();
  return v && !/^[0-9]{1,10}$/.test(v) ? 'Chiffres uniquement, 10 au plus.' : null;
}
