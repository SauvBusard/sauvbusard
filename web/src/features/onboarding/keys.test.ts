import { describe, expect, it } from 'vitest';
import { commandFor, consumesArrows, type FocusContext } from './keys';

const key = (k: string, mods: Partial<{ ctrlKey: boolean; metaKey: boolean; altKey: boolean; shiftKey: boolean }> = {}) => ({ key: k, ctrlKey: false, metaKey: false, altKey: false, shiftKey: false, ...mods });
const focus = (f: Partial<FocusContext> = {}): FocusContext => ({ inPopover: false, onControl: false, typing: false, arrowConsumer: false, modalOpen: false, idle: false, ...f });

describe('clavier de la visite', () => {
  it('flèches, Entrée et Échap depuis la bulle', () => {
    expect(commandFor(key('ArrowRight'), focus({ inPopover: true }))).toBe('next');
    expect(commandFor(key('ArrowLeft'), focus({ inPopover: true }))).toBe('prev');
    expect(commandFor(key('Enter'), focus({ inPopover: true }))).toBe('next');
    expect(commandFor(key('Escape'), focus({ inPopover: true }))).toBe('close');
  });

  it('laisse Entrée au bouton qui a le focus', () => {
    expect(commandFor(key('Enter'), focus({ inPopover: true, onControl: true }))).toBeNull();
    expect(commandFor(key('Enter'), focus({ onControl: true }))).toBeNull();
  });

  it('ne vole ni la saisie, ni les flèches d’un composant, ni un dialogue ouvert', () => {
    expect(commandFor(key('ArrowRight'), focus({ typing: true, arrowConsumer: true }))).toBeNull();
    expect(commandFor(key('Escape'), focus({ typing: true }))).toBeNull();
    expect(commandFor(key('ArrowLeft'), focus({ arrowConsumer: true }))).toBeNull();
    expect(commandFor(key('Escape'), focus({ inPopover: true, modalOpen: true }))).toBeNull();
    expect(commandFor(key('ArrowRight', { ctrlKey: true }), focus({ inPopover: true }))).toBeNull();
  });

  it('fonctionne sans focus particulier', () => {
    expect(commandFor(key('ArrowRight'), focus({ idle: true }))).toBe('next');
    expect(commandFor(key('Enter'), focus({ idle: true }))).toBe('next');
    expect(commandFor(key('ArrowRight'), focus({ onControl: true }))).toBe('next');
  });
});

describe('composants qui consomment les flèches', () => {
  const el = (tag: string, attrs: Record<string, string> = {}, parent: unknown = null, classes: string[] = []) =>
    ({ tagName: tag, getAttribute: (n: string) => attrs[n] ?? null, classList: { contains: (c: string) => classes.includes(c) }, parentElement: parent }) as unknown as Element;
  it('reconnaît champs, rôles ARIA, carte et éditeur', () => {
    const body = el('BODY');
    expect(consumesArrows(el('INPUT', {}, body))).toBe(true);
    expect(consumesArrows(el('BUTTON', { role: 'tab' }, body))).toBe(true);
    expect(consumesArrows(el('SPAN', {}, el('DIV', { role: 'radiogroup' }, body)))).toBe(true);
    expect(consumesArrows(el('CANVAS', {}, body, ['maplibregl-canvas']))).toBe(true);
    expect(consumesArrows(el('BUTTON', {}, body))).toBe(false);
    expect(consumesArrows(null)).toBe(false);
  });
});
