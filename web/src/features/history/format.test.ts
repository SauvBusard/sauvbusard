import { describe, expect, it } from 'vitest';
import { ApiError, quoteEtag } from '../../lib/api';
import { ifMatchOf } from './api';
import {
  actorLabel,
  bulkFailure,
  changeLine,
  changesSummary,
  confirmBulkLabel,
  countLabel,
  diffTitle,
  PREVIEW_OUTDATED_MESSAGE,
  previousVersion,
  restoredToast,
  revertFailure,
  revertTitle,
  STALE_MESSAGE,
  todayIso,
  viaLabel,
  whenLabel,
} from './format';

const problem = (status: number, code: string) => new ApiError(status, { type: 'about:blank', title: code, status, code });

describe('viaLabel', () => {
  it('names every channel in plain French', () => {
    expect(viaLabel('app')).toBe('via l’app');
    expect(viaLabel('web')).toBe('via le site');
    expect(viaLabel('token')).toBe('via un jeton');
    expect(viaLabel('admin')).toBe('par l’administration');
    expect(viaLabel('system')).toBe('automatique');
  });
});

describe('actorLabel', () => {
  it('falls back to « un membre » when the pseudonym is hidden', () => {
    expect(actorLabel({ actor_pseudonym: 'obs_alice', kind: 'update', via: 'web' })).toBe('obs_alice');
    expect(actorLabel({ actor_pseudonym: null, kind: 'update', via: 'web' })).toBe('un membre');
    expect(actorLabel({ actor_pseudonym: null, kind: 'initial', via: 'system' })).toBe('système');
  });
});

describe('whenLabel', () => {
  it('prints Paris time', () => {
    expect(whenLabel('2026-12-23T22:30:00Z')).toBe('23/12/2026 23:30');
    expect(whenLabel('2026-06-14T22:30:00Z')).toBe('15/06/2026 00:30');
  });

  it('gives the Paris day for a late evening instant', () => {
    expect(todayIso(new Date('2026-12-23T23:30:00Z'))).toBe('2026-12-24');
  });
});

describe('change summaries', () => {
  const effectif = { label: 'Effectif', before_text: '3', after_text: '1' };
  const indice = { label: 'Indice', before_text: '—', after_text: '4' };

  it('builds one line per change', () => {
    expect(changeLine(effectif)).toBe('Effectif : 3 → 1');
    expect(changesSummary([effectif, indice])).toBe('Effectif : 3 → 1 ; Indice : — → 4');
    expect(changesSummary([])).toBe('');
  });
});

describe('texts', () => {
  it('formats titles and toasts', () => {
    expect(revertTitle(3)).toBe('Revenir à la version 3 ?');
    expect(restoredToast(1)).toBe('Version 1 restaurée');
    expect(diffTitle(1, 4, 4)).toBe('Version 1 → version actuelle');
    expect(diffTitle(3, 4, 4)).toBe('Version 3 → version actuelle');
    expect(diffTitle(2, 4, 3)).toBe('Version 2 → version 3');
  });

  it('counts the items of a bulk revert', () => {
    expect(countLabel(2)).toBe('2 éléments seront rétablis');
    expect(countLabel(1)).toBe('1 élément sera rétabli');
    expect(confirmBulkLabel(2)).toBe('Annuler ces 2 modifications');
    expect(confirmBulkLabel(1)).toBe('Annuler cette modification');
  });
});

describe('previousVersion', () => {
  it('has none for the first or initial version', () => {
    expect(previousVersion(1, 'create')).toBeNull();
    expect(previousVersion(2, 'initial')).toBeNull();
    expect(previousVersion(4, 'update')).toBe(3);
  });
});

describe('If-Match', () => {
  it('sends the version number, quoted, never a timestamp', () => {
    expect(ifMatchOf(4)).toBe('4');
    expect(quoteEtag(ifMatchOf(4))).toBe('"4"');
  });
});

describe('revertFailure', () => {
  it('maps a stale write to the reload message', () => {
    expect(revertFailure(problem(412, 'stale'))).toEqual({ kind: 'stale', message: STALE_MESSAGE });
    expect(STALE_MESSAGE).toBe('Cet élément a changé entre-temps. L’historique est rechargé : vérifiez avant de recommencer.');
  });

  it('tells apart the other refusals', () => {
    expect(revertFailure(problem(409, 'version_is_current')).kind).toBe('is_current');
    expect(revertFailure(problem(403, 'forbidden')).kind).toBe('forbidden');
    expect(revertFailure(problem(428, 'precondition_required')).kind).toBe('precondition');
    expect(revertFailure(problem(500, 'internal')).kind).toBe('other');
    expect(revertFailure(new Error('boom')).kind).toBe('other');
  });
});

describe('bulkFailure', () => {
  it('asks to preview again when the list changed', () => {
    expect(bulkFailure(problem(409, 'preview_outdated'))).toBe(PREVIEW_OUTDATED_MESSAGE);
    expect(PREVIEW_OUTDATED_MESSAGE).toBe('La liste a changé : prévisualisez à nouveau.');
  });

  it('explains the size limit', () => {
    expect(bulkFailure(problem(422, 'too_many_changes'))).toContain('5 000');
  });
});
