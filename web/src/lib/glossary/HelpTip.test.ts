import { render } from 'svelte/server';
import { describe, expect, it } from 'vitest';
import HelpTip from './HelpTip.svelte';

describe('HelpTip', () => {
  it('renders an accessible help button for a glossary field', () => {
    const { body } = render(HelpTip, { props: { field: 'nest_type' } });
    expect(body).toContain('aria-label="Aide : Type de nid"');
    expect(body).toContain('data-testid="glossary.help.nest_type"');
    expect(body).toContain('aria-haspopup="dialog"');
    expect(body).toContain('aria-expanded="false"');
    expect(body).not.toContain('glossary.popover');
  });

  it('uses the shared id for male and female fields', () => {
    expect(render(HelpTip, { props: { field: 'male_melanistic' } }).body).toContain('data-testid="glossary.help.melanistic"');
  });

  it('suffixes the test id with the scope to keep repeated tips unique', () => {
    expect(render(HelpTip, { props: { field: 'adult_identity#male' } }).body).toContain('data-testid="glossary.help.adult_identity.male"');
    expect(render(HelpTip, { props: { field: 'adult_identity#female' } }).body).toContain('data-testid="glossary.help.adult_identity.female"');
  });

  it('renders nothing for a field without glossary entry', () => {
    expect(render(HelpTip, { props: { field: 'species' } }).body).not.toContain('button');
  });
});
