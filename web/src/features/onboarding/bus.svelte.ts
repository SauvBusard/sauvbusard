import type { Component } from 'svelte';
import type { ChapterId } from './catalog';

export type TutorialRequest = { kind: 'panel' } | { kind: 'chapter'; id: ChapterId };

export const tutorial = $state({
  requests: [] as TutorialRequest[],
  dock: null as Component<{ rail: boolean }> | null,
});

export function openTutorial(): void {
  tutorial.requests = [...tutorial.requests, { kind: 'panel' }];
}

export function startTutorial(id: ChapterId): void {
  tutorial.requests = [...tutorial.requests, { kind: 'chapter', id }];
}
