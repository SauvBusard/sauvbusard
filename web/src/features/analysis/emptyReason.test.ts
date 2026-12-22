import { describe, expect, it } from 'vitest';
import { sectorEmptyText } from './emptyReason';

describe('sectorEmptyText', () => {
  it('says that no sector is defined', () => {
    expect(sectorEmptyText(0, 'success')).toMatch(/^Aucun secteur défini/);
    expect(sectorEmptyText(0, 'agreement')).toMatch(/^Aucun secteur défini/);
  });
  it('says that there are not enough nests once sectors exist', () => {
    expect(sectorEmptyText(4, 'success')).toMatch(/^Pas assez de nids/);
    expect(sectorEmptyText(4, 'agreement')).toMatch(/^Pas assez de nids/);
  });
});
