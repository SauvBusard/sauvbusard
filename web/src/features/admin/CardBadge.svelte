<script lang="ts">
  import CircleCheckIcon from '@lucide/svelte/icons/circle-check';
  import EyeIcon from '@lucide/svelte/icons/eye';
  import MinusIcon from '@lucide/svelte/icons/minus';
  import RefreshCwIcon from '@lucide/svelte/icons/refresh-cw';
  import TriangleAlertIcon from '@lucide/svelte/icons/triangle-alert';
  import Badge from '../../lib/ui/Badge.svelte';
  import { CARD_BADGE } from '../auth/cardLogic';
  import type { AdminMembershipCard } from './api';
  import { requestTooltip } from './cards';

  let { card, testid }: { card: AdminMembershipCard; testid?: string } = $props();

  const ICONS = { submitted: EyeIcon, verified: CircleCheckIcon, missing: TriangleAlertIcon, requested: RefreshCwIcon, not_required: MinusIcon };
  const spec = $derived(CARD_BADGE[card.state]);
</script>

<span class="wrap" title={card.state === 'requested' ? requestTooltip(card) : undefined}>
  <Badge tone={spec.tone} icon={ICONS[card.state]} {testid}>{spec.label}</Badge>
</span>

<style>
  .wrap {
    display: inline-flex;
  }
</style>
