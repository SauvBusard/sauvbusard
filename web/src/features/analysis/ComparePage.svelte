<script lang="ts">
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { sectorEmptyText } from './emptyReason';
  import ArrowDownIcon from '@lucide/svelte/icons/arrow-down';
  import ArrowUpIcon from '@lucide/svelte/icons/arrow-up';
  import MinusIcon from '@lucide/svelte/icons/minus';
  import { compareZone, toneOf, type Indicator } from '../../lib/opendata/compare';
  import { liveQuery } from '../../lib/opendata/liveQuery.svelte';
  import { palette } from '../../lib/opendata/plot.svelte';
  import { compareEffortSql, compareNestsSql } from '../../lib/opendata/queries.effort';
  import { currentFilters } from '../../lib/opendata/scope.svelte';
  import { scopeParts } from '../../lib/opendata/scopeLabel';
  import { departementLabel, snapshot } from '../../lib/opendata/snapshot.svelte';
  import { formatDate, formatInt, formatNumber, NBSP, NNBSP } from '../../lib/ui/format';
  import AnalysisPage from './components/AnalysisPage.svelte';
  import StatTable, { type TableCell } from './components/StatTable.svelte';

  type NestRow = { key: string; year: number; nests: number; successes: number; finished: number; s: number; q: number; fledged: number };
  type EffRow = { key: string; year: number; k: number; days: number };

  const filters = $derived(currentFilters());
  const year = $derived(filters.year ?? snapshot.catalog?.years[0] ?? new Date().getFullYear());
  const p = $derived(palette());

  const depNests = liveQuery<NestRow>(() => compareNestsSql('departement_code', filters, year));
  const depEffort = liveQuery<EffRow>(() => compareEffortSql('departement_code', filters, year));
  const secNests = liveQuery<NestRow>(() => compareNestsSql('sector_id', filters, year));
  const secEffort = liveQuery<EffRow>(() => compareEffortSql('sector_id', filters, year));

  const sectorName = (code: string) => snapshot.catalog?.sectors.find((s) => s.value === code)?.label ?? code;

  const COLUMNS = ['Nids', 'Taux de succès', 'Jeunes par nid', 'Jeunes à l’envol', 'Indice d’effort'];

  function show(ind: Indicator, kind: 'int' | 'pct' | 'num' | 'idx'): string {
    if (ind.value === null) return '–';
    if (kind === 'int') return formatInt(ind.value);
    if (kind === 'pct') return `${formatNumber(ind.value * 100, 0)}${NNBSP}%`;
    return formatNumber(ind.value, kind === 'idx' ? 1 : 2);
  }

  function delta(ind: Indicator, kind: 'int' | 'pct' | 'num' | 'idx'): string {
    if (ind.change === null || ind.baseline === null) return 'pas de base';
    const base = kind === 'pct' ? `${formatNumber(ind.baseline * 100, 0)}${NNBSP}%` : kind === 'int' ? formatNumber(ind.baseline, 1) : formatNumber(ind.baseline, kind === 'idx' ? 1 : 2);
    const amount = ind.points ? `${ind.change > 0 ? '+' : ''}${formatNumber(ind.change * 100, 0)}${NBSP}pt` : `${ind.change > 0 ? '+' : ''}${formatNumber(ind.change * 100, 0)}${NNBSP}%`;
    return `${amount} (moy.${NBSP}${base})${ind.disjoint ? ' · intervalles disjoints' : ''}`;
  }

  const KINDS = ['int', 'pct', 'num', 'int', 'idx'] as const;

  type Model = { rows: TableCell[][]; deltas: (string | null)[][]; tones: (number | null)[][]; signs: number[][] };

  function build(nests: NestRow[], effort: EffRow[], label: (k: string) => string): Model {
    const keys = [...new Set(nests.map((r) => r.key))].sort();
    const model: Model = { rows: [], deltas: [], tones: [], signs: [] };
    for (const key of keys) {
      const c = compareZone(
        nests.filter((r) => r.key === key),
        effort.filter((r) => r.key === key),
        year,
      );
      const inds = [c.nests, c.rate, c.productivity, c.fledged, c.effort];
      const row: TableCell[] = [label(key)];
      const deltas: (string | null)[] = [null];
      const tone: (number | null)[] = [null];
      const sign: number[] = [0];
      inds.forEach((ind, i) => {
        row.push(show(ind, KINDS[i]!));
        deltas.push(delta(ind, KINDS[i]!));
        tone.push(ind.change === null ? null : toneOf(ind.change));
        sign.push(ind.change === null ? 0 : Math.abs(ind.change) < 0.005 ? 0 : ind.change > 0 ? 1 : -1);
      });
      model.rows.push(row);
      model.deltas.push(deltas);
      model.tones.push(tone);
      model.signs.push(sign);
    }
    return model;
  }

  const failure = $derived(depNests.error || depEffort.error || secNests.error || secEffort.error);
  const busy = $derived(depNests.loading || depEffort.loading || secNests.loading || secEffort.loading);
  const dep = $derived(build(depNests.rows, depEffort.rows, departementLabel));
  const sec = $derived(build(secNests.rows, secEffort.rows, sectorName));
  const baselineText = $derived(`moyenne des saisons ${year - 3} à ${year - 1} présentes`);
  const context = $derived(scopeParts(filters, snapshot.catalog, { year: false }).join(' · '));
</script>

{#snippet cellOf(model: Model, value: TableCell, r: number, c: number)}
  {#if c === 0}
    {value}
  {:else}
    <span class="pair">
      <span class="value">{value ?? '–'}</span>
      {#if model.tones[r]?.[c] !== null && model.tones[r]?.[c] !== undefined}
        <span class="delta" style:--tone={p.div[model.tones[r]![c]!]}>
          {#if model.signs[r]![c]! > 0}<ArrowUpIcon size={14} strokeWidth={2} aria-hidden="true" />{:else if model.signs[r]![c]! < 0}<ArrowDownIcon size={14} strokeWidth={2} aria-hidden="true" />{:else}<MinusIcon size={14} strokeWidth={2} aria-hidden="true" />{/if}
          {model.deltas[r]![c]}
        </span>
      {:else}
        <span class="nobase">{model.deltas[r]![c]}</span>
      {/if}
    </span>
  {/if}
{/snippet}

<AnalysisPage title="Comparaison" lead={`Saison ${year} contre la ${baselineText}. L’indice d’effort est le nombre d’observations pour 100 jours-observateur. Les écarts sont des indications : « intervalles disjoints » signale des intervalles à 95 % qui ne se recouvrent pas, ce n’est pas un test.`}>
  <p class="context">{context} · Données du {formatDate(snapshot.manifest?.generated_at ?? null)}</p>

  {#if failure}
    <ErrorState title="Comparaison indisponible" message={`Le calcul a échoué : ${failure}`} onretry={() => [depNests, depEffort, secNests, secEffort].forEach((q) => q.retry())} />
  {/if}

  <section class="card" aria-busy={busy}>
    <h2>Par département</h2>
    <StatTable
      columns={['Département', ...COLUMNS]}
      rows={dep.rows}
      testid="analysis.compare.table"
      caption={`Saison ${year} contre la ${baselineText}, par département`}
      selectedRow={null}
      stacked
    >
      {#snippet cell(value, r, c)}{@render cellOf(dep, value, r, c)}{/snippet}
    </StatTable>
  </section>

  <section class="card">
    <h2>Par secteur</h2>
    <StatTable
      columns={['Secteur', ...COLUMNS]}
      rows={sec.rows}
      testid="analysis.compare.table.sector"
      caption={`Saison ${year} contre la ${baselineText}, par secteur`}
      empty={sectorEmptyText(snapshot.catalog?.sectors.length ?? 0, 'success')}
      stacked
    >
      {#snippet cell(value, r, c)}{@render cellOf(sec, value, r, c)}{/snippet}
    </StatTable>
  </section>
</AnalysisPage>

<style>
  .card {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
    min-width: 0;
  }
  .context {
    color: var(--text-muted);
    font: var(--text-sm);
  }
  .pair {
    display: grid;
    justify-items: start;
    gap: 2px;
    padding: var(--space-1) 0;
  }
  .value {
    font-weight: 600;
  }
  .nobase {
    color: var(--text-muted);
    font-size: var(--text-xs);
  }
  .delta :global(svg) {
    flex: none;
  }
  .delta {
    display: inline-flex;
    align-items: center;
    gap: var(--space-1);
    padding: 2px var(--space-2);
    border-radius: var(--radius-control);
    background: color-mix(in srgb, var(--tone) 18%, transparent);
    box-shadow: inset 3px 0 0 var(--tone);
    font-size: var(--text-xs);
  }
</style>
