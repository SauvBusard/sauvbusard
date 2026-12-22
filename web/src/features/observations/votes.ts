import type { VoteSummary } from './types';

export type VoteValue = -1 | 1;

export function nextVote(current: VoteValue | null, clicked: VoteValue): VoteValue | null {
  return current === clicked ? null : clicked;
}

export interface VoteState {
  votes_up: number;
  votes_down: number;
  my_vote: VoteValue | null;
}

export function applyVote(state: VoteState, clicked: VoteValue): VoteState {
  const next = nextVote(state.my_vote, clicked);
  let up = state.votes_up;
  let down = state.votes_down;
  if (state.my_vote === 1) up -= 1;
  if (state.my_vote === -1) down -= 1;
  if (next === 1) up += 1;
  if (next === -1) down += 1;
  return { votes_up: Math.max(0, up), votes_down: Math.max(0, down), my_vote: next };
}

export function fromSummary(s: VoteSummary): VoteState & { score: number } {
  return { votes_up: s.votes_up, votes_down: s.votes_down, my_vote: s.my_vote, score: s.score };
}
