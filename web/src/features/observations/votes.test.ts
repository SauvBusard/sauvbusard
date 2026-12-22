import { describe, expect, it } from 'vitest';
import { applyVote, nextVote } from './votes';

describe('votes', () => {
  it('toggles the same vote off and replaces the opposite one', () => {
    expect(nextVote(null, 1)).toBe(1);
    expect(nextVote(1, 1)).toBeNull();
    expect(nextVote(1, -1)).toBe(-1);
  });
  it('adjusts counters through the sequence of the scenario', () => {
    let s = { votes_up: 4, votes_down: 1, my_vote: null as 1 | -1 | null };
    s = applyVote(s, 1);
    expect(s).toEqual({ votes_up: 5, votes_down: 1, my_vote: 1 });
    s = applyVote(s, -1);
    expect(s).toEqual({ votes_up: 4, votes_down: 2, my_vote: -1 });
    s = applyVote(s, -1);
    expect(s).toEqual({ votes_up: 4, votes_down: 1, my_vote: null });
  });
});
