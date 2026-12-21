<script lang="ts">
  import { api } from '../../lib/api';
  import { useQuery } from '../../lib/data';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import ObservationForm from './ObservationForm.svelte';
  import type { ObservationRecord } from './observation';

  let { params }: { params: Record<string, string> } = $props();

  const returnTo = $derived.by(() => {
    const previous = (history.state as { from?: unknown } | null)?.from;
    return typeof previous === 'string' && previous.startsWith('/') && !previous.includes('/modifier') ? previous : `/observations?fiche=o:${params.id}`;
  });

  const query = useQuery(
    () => `observations/${params.id}`,
    (signal) => api<ObservationRecord>(`/observations/${params.id}`, { signal }),
  );
</script>

{#if query.data}
  {#key query.data.id}
    <ObservationForm record={query.data} {returnTo} />
  {/key}
{:else if query.error}
  <ErrorState title="Impossible de charger l’observation" message="Cet élément n’existe pas ou a été supprimé." onretry={() => query.refresh()} />
{:else}
  <Skeleton variant="rows" rows={8} />
{/if}
