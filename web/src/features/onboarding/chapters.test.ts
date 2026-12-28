import { describe, expect, it } from 'vitest';
import { CATALOG, chapterForPath, chaptersFor, viewerOf, type Viewer } from './catalog';
import { CHAPTERS, routeAt, stepsFor } from './chapters';
import { TASKS, progress, showDock, tasksFor } from './checklist';
import { emptyStore, markTask } from './state';

const member = { role: 'confirmed_observer' as const, approved: true };
const manager = { role: 'data_manager' as const, approved: true };
const admin = { role: 'admin' as const, approved: true };
const pending = { role: 'observer' as const, approved: false };

describe('catalogue', () => {
  it('chaque chapitre du catalogue a sa définition, dans le même ordre', () => {
    expect(CHAPTERS.map((c) => c.id)).toEqual(CATALOG.map((c) => c.id));
  });

  it('adapte les chapitres au rôle et à l’état du compte', () => {
    expect(chaptersFor(member).map((c) => c.id)).not.toContain('admin');
    expect(chaptersFor(admin).map((c) => c.id)).toContain('admin');
    expect(chaptersFor(pending).map((c) => c.id)).toEqual(['account']);
    expect(chaptersFor(null)).toEqual([]);
    expect(viewerOf({ role: 'observer', status: 'pending' }, true)).toEqual(pending);
  });

  it('associe une page à son chapitre pour le bouton « ? »', () => {
    expect(chapterForPath('/nids/abc', member)?.id).toBe('nests');
    expect(chapterForPath('/sql', member)?.id).toBe('analysis');
    expect(chapterForPath('/admin/validations', member)).toBeNull();
    expect(chapterForPath('/admin/validations', admin)?.id).toBe('admin');
    expect(chapterForPath('/compte', pending)?.id).toBe('account');
    expect(chapterForPath('/regles', member)).toBeNull();
  });
});

describe('textes des étapes', () => {
  it('au plus deux phrases courtes, un titre, des étapes uniques', () => {
    for (const c of CHAPTERS) {
      expect(new Set(c.steps.map((s) => s.id)).size).toBe(c.steps.length);
      for (const s of c.steps) {
        const sentences = s.body.split(/[.!?](?:\s|$)/).filter((x) => x.trim()).length;
        expect(sentences, `${c.id}.${s.id}`).toBeLessThanOrEqual(2);
        expect(s.body.length, `${c.id}.${s.id}`).toBeLessThanOrEqual(220);
        expect(s.title.length).toBeGreaterThan(0);
      }
    }
  });

  it('nomme les champs du nid en clair et renvoie vers l’aide', () => {
    const entry = CHAPTERS.find((c) => c.id === 'entry')!;
    const nest = entry.steps.find((s) => s.id === 'nest')!;
    expect(nest.body).toContain('type de culture');
    expect(nest.body).toContain('type de nid');
    const basics = CHAPTERS.find((c) => c.id === 'basics')!;
    expect(basics.steps.find((s) => s.id === 'help')!.body).toContain('glossaire');
  });

  it('ne présente jamais les données comme publiques', () => {
    for (const c of CHAPTERS) for (const s of c.steps) expect(`${s.title} ${s.body}`, `${c.id}.${s.id}`).not.toMatch(/ouvert(es)? à tous|publique|sans compte/i);
  });

  it('la route de reprise d’une étape est celle de la dernière étape qui en déclare une', () => {
    const nests = stepsFor(CHAPTERS.find((c) => c.id === 'nests')!, { viewer: member, compact: false });
    expect(routeAt(nests, 0)).toBe('/nids');
    expect(routeAt(nests, 2)).toBe('/nids');
    expect(routeAt(nests, 3)).toBe('/nids/*');
    const basics = stepsFor(CHAPTERS[0]!, { viewer: member, compact: false });
    expect(routeAt(basics, 0)).toBeNull();
  });

  it('la corbeille n’est pas montrée à un compte en attente', () => {
    const account = CHAPTERS.find((c) => c.id === 'account')!;
    expect(stepsFor(account, { viewer: pending, compact: false }).map((s) => s.id)).not.toContain('trash');
    expect(stepsFor(account, { viewer: member, compact: false }).map((s) => s.id)).toContain('trash');
  });

  it('la visite de l’analyse saute les pages réservées aux manageurs de données', () => {
    const analysis = CHAPTERS.find((c) => c.id === 'analysis')!;
    const ids = (viewer: Viewer) => stepsFor(analysis, { viewer, compact: false }).map((s) => s.id);
    expect(ids(member)).toEqual(['filters', 'tiles', 'charts']);
    expect(ids(manager)).toEqual(['filters', 'tiles', 'charts', 'sql', 'saved', 'exports', 'ai', 'ai_guide']);
    expect(ids(admin)).toEqual(ids(manager));
  });

  it('seul le chapitre de saisie est un exercice', () => {
    expect(CHAPTERS.filter((c) => c.practice).map((c) => c.id)).toEqual(['entry']);
  });
});

describe('premiers pas', () => {
  it('ne demande pas l’atelier SQL à un grade qui n’y a pas accès', () => {
    expect(tasksFor({ totpEnabled: false, sql: false }).map((t) => t.id)).not.toContain('sql');
    expect(tasksFor({ totpEnabled: false, sql: true }).map((t) => t.id)).toContain('sql');
    let s = { ...emptyStore(), welcomed: true };
    for (const t of tasksFor({ totpEnabled: false, sql: false })) s = markTask(s, t.id);
    expect(progress(s, { totpEnabled: false, sql: false }).complete).toBe(true);
    expect(progress(s, { totpEnabled: false }).complete).toBe(false);
  });

  it('se cochent, comptent la 2FA déjà active et disparaissent une fois finis ou masqués', () => {
    let s = { ...emptyStore(), welcomed: true };
    expect(progress(s, { totpEnabled: true }).done).toBe(1);
    for (const t of TASKS) s = markTask(s, t.id);
    expect(progress(s, { totpEnabled: false }).complete).toBe(true);
    expect(showDock(s, { totpEnabled: false }, true, true)).toBe(false);
    const fresh = { ...emptyStore(), welcomed: true };
    expect(showDock(fresh, { totpEnabled: false }, true, true)).toBe(true);
    expect(showDock({ ...fresh, dismissed: true }, { totpEnabled: false }, true, true)).toBe(false);
    expect(showDock(fresh, { totpEnabled: false }, false, true)).toBe(false);
    expect(showDock(fresh, { totpEnabled: false }, true, false)).toBe(false);
  });
});

describe('visite de la saisie', () => {
  it('annonce la nidification probable et non une observation sensible', () => {
    const step = CHAPTERS.flatMap((c) => c.steps).find((st) => st.id === 'behaviour')!;
    expect(step.title).toBe('Comportement');
    expect(step.body).toContain('nidification probable');
    expect(step.body).not.toMatch(/sensible/i);
  });
});
