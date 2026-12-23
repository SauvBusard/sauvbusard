import { describe, expect, it } from 'vitest';
import { acknowledge, autoEnabled, chapterStatus, emptyStore, finish, goto, markTask, newChapters, parseStore, pause, reset, resumeStep, start, storageKey, STORE_PREFIX } from './state';

describe('stockage par compte', () => {
  it('dérive une clé stable, propre à chaque compte, sans l’identifiant en clair', () => {
    const a = storageKey('019b0001-0000-7000-8000-000000000001');
    expect(a).toBe(storageKey('019b0001-0000-7000-8000-000000000001'));
    expect(a).not.toBe(storageKey('019b0001-0000-7000-8000-000000000002'));
    expect(a.startsWith(STORE_PREFIX)).toBe(true);
    expect(a).not.toContain('019b0001');
    expect(a.startsWith('sb.u.')).toBe(false);
  });

  it('relit ce qu’il écrit et ignore les données corrompues ou d’un autre schéma', () => {
    const s = markTask(start(acknowledge(emptyStore(), 1), 'map', '/analyse', ['nests'], 2), 'palette');
    expect(parseStore(JSON.stringify(s))).toEqual(s);
    expect(parseStore('{')).toEqual(emptyStore());
    expect(parseStore(JSON.stringify({ ...s, schema: 2 }))).toEqual(emptyStore());
    const odd = parseStore(JSON.stringify({ ...s, chapters: { map: { status: 'x', step: 1 }, nope: { status: 'done', step: 0 } }, tasks: ['palette', 'hack'], active: { chapter: 'map', step: -1, origin: '/' } }));
    expect(odd.chapters).toEqual({});
    expect(odd.tasks).toEqual(['palette']);
    expect(odd.active).toBeNull();
  });
});

describe('machine à états des chapitres', () => {
  it('démarre, avance, se met en pause puis reprend à la bonne étape', () => {
    let s = start(emptyStore(), 'map', '/carte');
    expect(chapterStatus(s, 'map')).toBe('progress');
    s = goto(s, 3);
    expect(s.active?.step).toBe(3);
    s = pause(s);
    expect(s.active).toBeNull();
    expect(chapterStatus(s, 'map')).toBe('progress');
    expect(resumeStep(s, 'map', false)).toBe(3);
    expect(resumeStep(s, 'map', true)).toBe(0);
  });

  it('termine un chapitre, coche la tâche de prise en main et enchaîne la file', () => {
    const s = start(emptyStore(), 'basics', '/carte', ['map', 'nests']);
    const first = finish(s);
    expect(chapterStatus(first.store, 'basics')).toBe('done');
    expect(first.store.tasks).toContain('basics');
    expect(first.next).toBe('map');
    expect(first.store.active).toEqual({ chapter: 'map', step: 0, origin: '/carte', queue: ['nests'] });
    const last = finish(start(first.store, 'nests', '/carte'));
    expect(last.next).toBeNull();
    expect(last.store.active).toBeNull();
  });

  it('un chapitre terminé et rejoué reste terminé', () => {
    const done = finish(start(emptyStore(), 'map', '/carte')).store;
    expect(chapterStatus(goto(start(done, 'map', '/carte'), 2), 'map')).toBe('done');
    expect(resumeStep(done, 'map', false)).toBe(0);
  });

  it('réinitialise tout sauf la version vue', () => {
    const s = markTask(finish(start(acknowledge(emptyStore(), 1), 'map', '/')).store, 'sql');
    const r = reset(s);
    expect(r.welcomed).toBe(false);
    expect(r.tasks).toEqual([]);
    expect(r.chapters).toEqual({});
    expect(r.seen).toBe(1);
  });
});

describe('versions du tutoriel', () => {
  const catalog = [
    { id: 'basics' as const, since: 1 },
    { id: 'map' as const, since: 2 },
    { id: 'admin' as const, since: 2 },
  ];
  it('ne propose que les chapitres ajoutés depuis la dernière version vue', () => {
    const v1 = acknowledge(emptyStore(), 1);
    expect(newChapters(v1, catalog)).toEqual(['map', 'admin']);
    expect(newChapters(finish(start(v1, 'map', '/')).store, catalog)).toEqual(['admin']);
    expect(newChapters(acknowledge(v1, 2), catalog)).toEqual([]);
  });
  it('un premier accueil ne liste pas de nouveautés', () => {
    expect(newChapters(emptyStore(), catalog)).toEqual([]);
  });
});

describe('accueil automatique', () => {
  it('actif en production, désactivé par défaut dans un build QA, forçable des deux côtés', () => {
    expect(autoEnabled(null, false)).toBe(true);
    expect(autoEnabled(null, true)).toBe(false);
    expect(autoEnabled('on', true)).toBe(true);
    expect(autoEnabled('off', false)).toBe(false);
  });
});
