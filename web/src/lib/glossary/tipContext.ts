import { getContext, setContext, type Component } from 'svelte';

type TipComponent = Component<{ field: string }>;

const KEY = Symbol('help-tip');

export function provideHelpTip(component: TipComponent): void {
  setContext(KEY, component);
}

export function helpTipComponent(): TipComponent | undefined {
  return getContext<TipComponent | undefined>(KEY);
}
