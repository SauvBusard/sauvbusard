import { describe, expect, it } from 'vitest';
import { memberSince, toggleEndorsement, type PublicUser } from './format';

const user: PublicUser = {
  id: 'u', pseudonym: 'obs_bruno', display_name: null, role: 'observer', member_since: '2026-03', observation_count: 4, nest_count: 1,
  votes_up_received: 3, votes_down_received: 0, endorsement_count: 2, reputation: 40, reputation_level: 'silver', endorsed_by_me: false, blocked_by_me: false,
};

describe('profile helpers', () => {
  it('formats the membership month', () => {
    expect(memberSince('2026-03')).toBe('mars 2026');
    expect(memberSince('bad')).toBe('–');
  });
  it('toggles the endorsement and its counter', () => {
    const on = toggleEndorsement(user);
    expect(on).toMatchObject({ endorsed_by_me: true, endorsement_count: 3 });
    expect(toggleEndorsement(on)).toMatchObject({ endorsed_by_me: false, endorsement_count: 2 });
  });
});
