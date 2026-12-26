<script lang="ts">
  import { communeNameOf } from './commune';
  import { sectorName } from '../../lib/table/sectors.svelte';
  import { untrack } from 'svelte';
  import CopyIcon from '@lucide/svelte/icons/copy';
  import DownloadIcon from '@lucide/svelte/icons/download';
  import EllipsisIcon from '@lucide/svelte/icons/ellipsis';
  import FileSpreadsheetIcon from '@lucide/svelte/icons/file-spreadsheet';
  import FlagIcon from '@lucide/svelte/icons/flag';
  import PencilIcon from '@lucide/svelte/icons/pencil';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import UserXIcon from '@lucide/svelte/icons/user-x';
  import { setPageCrumb } from '../../app/pagemeta.svelte';
  import { href, navigate } from '../../app/router.svelte';
  import { api, apiUrl } from '../../lib/api';
  import { EXACT_SHEET_CONFIRM, exactSheetError, exactSheetUrl } from './exactSheet';
  import { useQuery } from '../../lib/data';
  import { fieldLabel } from '../../lib/glossary';
  import ListValue from '../../lib/glossary/ListValue.svelte';
  import { lightboxItems, openLightbox } from '../../lib/media';
  import { downloadBlob } from '../../lib/export/download';
  import { authorizedFetch, session } from '../../lib/session/index.svelte';
  import { allowedTransitions, viewerOf } from '../../lib/table/access';
  import { fullReference, labelOf, loadFullReference, speciesLabel } from '../../lib/table/reference.svelte';
  import { exportFileName } from '../../lib/export/filename';
  import { currentParams } from '../../lib/table/urlstate.svelte';
  import { setParams } from '../../lib/url';
  import Badge from '../../lib/ui/Badge.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDate, formatDateTime, formatInt } from '../../lib/ui/format';
  import Menu, { type MenuItem } from '../../lib/ui/Menu.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import SpeciesDot from '../../lib/ui/SpeciesDot.svelte';
  import StatusPill from '../../lib/ui/StatusPill.svelte';
  import Tabs from '../../lib/ui/Tabs.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { openReportDialog, toggleBlock } from '../moderation';
  import AddMedia from '../media/AddMedia.svelte';
  import LazyMiniMap from '../observations/LazyMiniMap.svelte';
  import ChicksTable from './ChicksTable.svelte';
  import { deleteRecord } from './edit';
  import { buildTimeline, nestWarnings, nextAction } from './lifecycle';
  import NestForm from './NestForm.svelte';
  import { nestAuthor, nestPermissions, nestView } from './privacy';
  import { TID as HISTORY_TID } from '../history/testids';
  import { TID } from './testids';
  import Thumb from './Thumb.svelte';
  import TimelineStrip from './TimelineStrip.svelte';
  import TransitionMenu from './TransitionMenu.svelte';
  import type { NestDetailRecord } from './types';
  import VisitsTable from './VisitsTable.svelte';

  let { params }: { params: Record<string, string> } = $props();
  const id = $derived(params.id ?? '');

  const viewer = $derived(viewerOf(session.me));
  const query = useQuery(
    () => `nests/${id}`,
    (signal) => api<NestDetailRecord>(`/nests/${id}`, { signal }),
  );
  const nest = $derived(query.data ? nestView(query.data, viewer) : null);
  const can = $derived(nest ? nestPermissions(nest, viewer) : null);
  let communeName = $state<string | null>(null);
  $effect(() => {
    const insee = nest?.commune_insee ?? null;
    communeName = null;
    void communeNameOf(insee).then((name) => {
      if ((nest?.commune_insee ?? null) === insee) communeName = name;
    });
  });
  const events = $derived(nest ? buildTimeline(nest) : []);
  const warnings = $derived(nest ? nestWarnings(nest as unknown as Record<string, unknown>) : []);
  const ref = $derived(fullReference.value);
  const targets = $derived(
    nest && can?.transition && ref ? allowedTransitions(viewer, nest, ref.nest_status_transitions, ref.nest_statuses.map((s) => s.code)) : [],
  );
  const canBlock = $derived(!!nest?.author_id && nest.author_id !== viewer?.id && !nest.author_hidden);

  const urlTab = $derived(currentParams().get('onglet') ?? 'chronologie');
  let tab = $state(untrack(() => urlTab));
  $effect(() => {
    tab = urlTab;
  });
  $effect(() => {
    const t = tab;
    if (t !== untrack(() => urlTab)) setParams({ onglet: t === 'chronologie' ? null : t }, 'push');
  });

  $effect(() => {
    void loadFullReference();
  });

  let trashOpen = $state(false);
  let exporting = $state(false);
  let sheetOpen = $state(false);
  let sheetBusy = $state(false);

  const tabs = $derived([
    { value: 'chronologie', label: 'Chronologie' },
    { value: 'chicks', label: 'Poussins', count: nest?.chicks.length },
    { value: 'protection', label: 'Protection' },
    { value: 'media', label: 'Médias', count: nest ? nest.photos.length : undefined },
    ...(can?.edit ? [{ value: 'form', label: 'Fiche complète' }] : []),
    { value: 'history', label: 'Historique', testid: HISTORY_TID.tab },
  ]);

  $effect(() => {
    if (nest) setPageCrumb(nest.national_code ?? 'Nid sans code');
  });

  const lightbox = $derived(
    nest
      ? lightboxItems(nest.photos, [], {
          parent: { type: 'nest', id },
          title: nest.national_code ?? 'Nid sans code',
          subtitle: `Saison ${nest.season_year}`,
          author: nest.author_hidden ? null : nest.author_pseudonym,
          authorId: nest.author_id,
          meId: session.me?.id ?? null,
        })
      : [],
  );

  function openMedia(index: number, event: MouseEvent) {
    const origin = event.currentTarget instanceof HTMLElement ? event.currentTarget : null;
    openLightbox(lightbox, index, { origin, onremoved: () => void query.refresh() });
  }

  async function refresh() {
    await query.refresh();
  }

  function copyLink() {
    void navigator.clipboard?.writeText(`${window.location.origin}${href(`/nids/${id}`)}`).then(() => toast('Lien copié.', { tone: 'success' }));
  }

  async function trash() {
    const outcome = await deleteRecord('nest', id);
    if (!outcome.ok) {
      toast(outcome.message ?? 'Suppression impossible.', { tone: 'error' });
      return;
    }
    navigate('/nids');
  }

  async function exportExact() {
    if (!nest) return;
    exporting = true;
    try {
      const response = await authorizedFetch(apiUrl('/exports/nests.csv', { exact: true, year: nest.season_year, sector_id: nest.sector_id }));
      if (!response.ok) throw new Error('export');
      downloadBlob(await response.blob(), exportFileName('bordereau-exact', [nest.national_code ?? `saison ${nest.season_year}`], 'csv'));
    } catch {
      toast('Export du bordereau impossible.', { tone: 'error' });
    } finally {
      exporting = false;
    }
  }

  async function exportSheet() {
    if (!nest) return;
    sheetBusy = true;
    try {
      const response = await authorizedFetch(exactSheetUrl(id));
      if (!response.ok) {
        toast(exactSheetError(response.status), { tone: 'error' });
        return;
      }
      downloadBlob(await response.blob(), exportFileName('fiche-exacte', [nest.national_code ?? id.slice(-8)], 'csv'));
      toast('Fiche exacte exportée.', { tone: 'success' });
    } catch {
      toast('Export de la fiche impossible : connexion perdue.', { tone: 'error' });
    } finally {
      sheetBusy = false;
    }
  }

  function focusVisit(visitId: string) {
    tab = 'chronologie';
    queueMicrotask(() => {
      const row = document.querySelector<HTMLElement>(`[data-testid^="nest.visits.cell.${visitId}"]`);
      row?.scrollIntoView({ block: 'nearest' });
      row?.focus();
    });
  }

  const moreItems = $derived<MenuItem[]>([
    { id: 'copy', label: 'Copier le lien', icon: CopyIcon, onselect: copyLink },
    { id: 'report', label: 'Signaler', icon: FlagIcon, testid: 'nest.report', onselect: () => void openReportDialog({ type: 'nest', id, authorId: nest?.author_id, label: nest?.national_code ?? 'Nid' }) },
    ...(can?.exactSheet ? [{ id: 'sheet', label: 'Exporter la fiche exacte (CSV)', icon: FileSpreadsheetIcon, testid: TID.exportSheet, onselect: () => (sheetOpen = true) } satisfies MenuItem] : []),
    ...(canBlock ? [{ id: 'block', label: 'Masquer cet utilisateur', icon: UserXIcon, onselect: () => void toggleBlock(nest!.author_id!) } satisfies MenuItem] : []),
    ...(can?.trash ? [{ id: 'trash', label: 'Mettre à la corbeille', icon: Trash2Icon, danger: true, separatorBefore: true, onselect: () => (trashOpen = true) } satisfies MenuItem] : []),
  ]);

  const fact = (v: number | null | undefined) => (v === null || v === undefined ? '–' : formatInt(v));
</script>


<div class="screen" data-testid={TID.screen}>
  {#if query.error && !query.data}
    <ErrorState heading title="Impossible de charger le nid" message="La fiche n’a pas pu être chargée ou n’existe pas." onretry={() => void query.refresh()} testid={TID.error} />
  {:else if !nest || !can}
    <div data-testid={TID.loading}><Skeleton variant="rows" rows={8} /></div>
  {:else}
    <header class="head">
      <div class="title">
        <div class="line">
          <h1 class={{ mono: !!nest.national_code }}>{nest.national_code ?? 'Nid sans code'}</h1>
          <StatusPill code={nest.status} species={nest.species} testid={TID.status} />
          {#if nest.under_review}<Badge tone="warning">En cours d’examen</Badge>{/if}
        </div>
        <p class="meta">
          <SpeciesDot code={nest.species} />
          <span>· <ListValue list="nest_type" code={nest.nest_type} />{#if nest.sheet_type === 'CPL'} · <ListValue list="sheet_type" code={nest.sheet_type} />{/if}{nest.local_code ? ` · ${fieldLabel('local_code').toLowerCase()} ${nest.local_code}` : ''}</span>
        </p>
        <p class="meta muted">
          {nest.lieu_dit ?? 'Lieu-dit inconnu'}{#if communeName} · {communeName}{/if}{#if nest.commune_insee} <small class="insee">INSEE {nest.commune_insee}</small>{/if} ·
          Dép. {nest.departement_code ?? '–'}{nest.sector_id ? ` · ${sectorName(nest.sector_id)}` : ''} · Saison {nest.season_year} · auteur {nestAuthor(nest)}
        </p>
        <p class="next" data-testid={TID.nextAction}><span class="muted">Action conseillée</span> {nextAction(nest.status)}</p>
      </div>
      <div class="actions">
        {#if can.edit}
          <Button icon={PencilIcon} onclick={() => (tab = 'form')} testid={TID.edit}>Modifier</Button>
        {/if}
        {#if can.transition && targets.length}
          <TransitionMenu nestId={id} {targets} onchanged={refresh} />
        {/if}
        {#if can.sectorSheet}
          <Button icon={DownloadIcon} loading={exporting} onclick={() => void exportExact()} testid={TID.exportExact}>Bordereau exact (CSV)</Button>
        {/if}
        <Menu items={moreItems} label="Plus d’actions" testid={TID.more}>
          {#snippet trigger({ props })}
            <Button icon={EllipsisIcon} aria-label="Plus d’actions" {...props}></Button>
          {/snippet}
        </Menu>
      </div>
    </header>

    <div class="cols">
      <div class="main">
        <Tabs {tabs} bind:value={tab} label="Sections de la fiche" testid={TID.tabs}>
          {#snippet panel(value)}
            {#if value === 'chronologie'}
              <div class="stack">
                <TimelineStrip {events} onvisit={focusVisit} />
                <VisitsTable nestId={id} visits={nest.visits} canEdit={can.addChildren} onchanged={refresh} />
                <ChicksTable nestId={id} species={nest.species} chicks={nest.chicks} canEdit={can.addChildren} onchanged={refresh} />
              </div>
            {:else if value === 'chicks'}
              <ChicksTable nestId={id} species={nest.species} chicks={nest.chicks} canEdit={can.addChildren} onchanged={refresh} />
            {:else if value === 'protection'}
              <dl class="facts" data-testid={TID.protection}>
                <dt>{fieldLabel('protection_method')}</dt><dd><ListValue list="protection_method" code={nest.protection_method} /></dd>
                <dt>{fieldLabel('stakes')}</dt><dd>{nest.stakes ? 'Oui' : 'Non'}</dd>
                <dt>Posée le</dt><dd class="tnum">{formatDate(nest.protection_installed_on)}</dd>
                <dt>Retirée le</dt><dd class="tnum">{formatDate(nest.protection_removed_on)}</dd>
                <dt>Déplacements</dt><dd class="tnum">{nest.protection_moves.length ? `${nest.protection_moves.join(', ')} m (total ${formatInt(nest.protection_moves_total_m)} m)` : 'Aucun'}</dd>
                <dt>Drone</dt><dd>{nest.drone_used ? `Oui, ${nest.drone_flights} survol${nest.drone_flights > 1 ? 's' : ''}` : 'Non'}</dd>
              </dl>
            {:else if value === 'media'}
              <div class="thumbs" data-testid={TID.media}>
                {#each nest.photos as photo, i (photo.id)}
                  <Thumb url={photo.url_thumb} alt="Photo du nid {i + 1}" size={132} testid={TID.panelPhoto(i)} onopen={(e) => openMedia(i, e)} />
                {:else}
                  <p class="muted">Aucune photo pour ce nid.</p>
                {/each}
              </div>
              {#if can.edit}
                <AddMedia parent={{ type: 'nest', id }} existing={{ photos: nest.photos.length, videos: 0 }} onuploaded={refresh} />
              {/if}
            {:else if value === 'form' && can.edit}
              <NestForm {nest} canContact={can.farmerContact} onchanged={refresh} />
            {:else if value === 'history'}
              {#if can.edit}
                {#await import('../history/HistoryPanel.svelte') then { default: HistoryPanel }}
                  <HistoryPanel type="nest" {id} />
                {/await}
                <h3 class="status-title">Changements de statut</h3>
              {/if}
              <ol class="history" data-testid={TID.history}>
                {#each [...nest.status_history].reverse() as e (e.id)}
                  <li>
                    <span class="tnum muted">{formatDateTime(e.changed_at)}</span>
                    <span>{e.from_status ? labelOf(ref?.nest_statuses, e.from_status) : 'Création'} → <strong>{labelOf(ref?.nest_statuses, e.to_status)}</strong></span>
                    <span class="muted">{e.actor_pseudonym ?? 'Compte supprimé'}{e.note ? ` · ${e.note}` : ''}</span>
                  </li>
                {:else}
                  <li class="muted">Aucun changement de statut.</li>
                {/each}
              </ol>
            {/if}
          {/snippet}
        </Tabs>
      </div>

      <aside class="side" aria-label="Résumé du nid">
        <section class="card map">
          <h2>Position</h2>
          <LazyMiniMap
            lat={nest.lat}
            lon={nest.lon}
            kind="nest"
            code={nest.status}
            species={nest.species}
            label="Position exacte du nid"
          />
        </section>
        {#if can.farmerContact && nest.farmer_contact}
          <section class="card" data-testid={TID.farmerContact}>
            <h2>Contact agriculteur (privé)</h2>
            <p class="contact">{nest.farmer_contact}</p>
          </section>
        {/if}
        <section class="card" data-testid={TID.factsId}>
          <h2>Identification</h2>
          <dl class="facts">
            <dt>Couple localisé le</dt><dd class="tnum">{formatDate(nest.pair_found_on)}</dd>
            <dt>Nid localisé le</dt><dd class="tnum">{formatDate(nest.nest_found_on)}</dd>
            <dt>Première visite le</dt><dd class="tnum">{formatDate(nest.first_visit_on)}</dd>
            {#if nest.brood_stage_first_visit}<dt>Stade à la 1re visite</dt><dd>{nest.brood_stage_first_visit}</dd>{/if}
            <dt>Drone</dt><dd>{nest.drone_used ? `Oui, ${nest.drone_flights} survol${nest.drone_flights > 1 ? 's' : ''}` : 'Non'}</dd>
          </dl>
        </section>
        <section class="card" data-testid={TID.factsLaying}>
          <h2>Ponte et jeunes</h2>
          <dl class="facts">
            <dt>Œufs</dt><dd class="tnum">{fact(nest.eggs_count)}{#if nest.laying_code} · <ListValue list="laying_code" code={nest.laying_code} />{/if}</dd>
            <dt>Ponte estimée</dt><dd class="tnum">{formatDate(nest.laying_estimated_on)}</dd>
            <dt>Non éclos</dt><dd class="tnum">{fact(nest.eggs_unhatched)}</dd>
            <dt>Jeunes (max)</dt><dd class="tnum">{fact(nest.chicks_max)}</dd>
            <dt>Morts au nid</dt><dd class="tnum">{fact(nest.chicks_dead_in_nest)}</dd>
            <dt>Disparus</dt><dd class="tnum">{fact(nest.chicks_missing)}</dd>
            <dt>Bagués</dt><dd class="tnum">{fact(nest.chicks_ringed)}</dd>
            <dt>Envol avant moisson</dt><dd class="tnum">{fact(nest.fledged_before_harvest)}</dd>
            <dt>Envol après moisson</dt><dd class="tnum">{fact(nest.fledged_after_harvest)}</dd>
            <dt>Total à l’envol</dt><dd class="tnum">{fact(nest.fledged_total)}</dd>
            <dt>Bagués à l’envol</dt><dd class="tnum">{fact(nest.fledged_ringed)}</dd>
            <dt>Morts après envol</dt><dd class="tnum">{fact(nest.dead_after_fledging)}</dd>
            <dt>Date d’envol</dt><dd class="tnum">{formatDate(nest.fledging_on)}</dd>
            {#if nest.failure_cause}<dt>Cause de l’échec</dt><dd>{nest.failure_cause}</dd>{/if}
          </dl>
        </section>
        <section class="card" data-testid={TID.factsProtection}>
          <h2>Protection et agriculteur</h2>
          <dl class="facts">
            <dt>Accord agriculteur</dt>
            <dd>{labelOf(ref?.farmer_agreements, nest.farmer_agreement)}{nest.farmer_contacted_on ? ` · contacté le ${formatDate(nest.farmer_contacted_on)}` : ''}</dd>
            <dt>{fieldLabel('protection_method')}</dt><dd><ListValue list="protection_method" code={nest.protection_method} /></dd>
            <dt>{fieldLabel('stakes')}</dt><dd>{nest.stakes ? 'Oui' : 'Non'}</dd>
            <dt>Posée le</dt><dd class="tnum">{formatDate(nest.protection_installed_on)}</dd>
            <dt>Retirée le</dt><dd class="tnum">{formatDate(nest.protection_removed_on)}</dd>
          </dl>
        </section>
        <section class="card" data-testid={TID.factsCrop}>
          <h2>Culture et moisson</h2>
          <dl class="facts">
            <dt>{fieldLabel('habitat')}</dt><dd><ListValue list="habitat" code={nest.habitat} /></dd>
            <dt>Moisson</dt><dd class="tnum">{formatDate(nest.harvest_on)}</dd>
            <dt>Précision</dt><dd><ListValue list="date_precision" code={nest.harvest_precision} /></dd>
          </dl>
        </section>
        <section class="card">
          <h2>Remarques</h2>
          <p class="remarks">{nest.remarks ?? '–'}</p>
          {#each can.edit ? warnings : [] as w, i (w.message)}
            <p class="warn" data-testid="nest.warning.{i}">{w.message}</p>
          {/each}
        </section>
      </aside>
    </div>

    <ConfirmDialog bind:open={sheetOpen} title="Exporter la fiche exacte ?" message={EXACT_SHEET_CONFIRM} confirmLabel="Exporter" busy={sheetBusy} onconfirm={exportSheet} testid={TID.exportSheetConfirm} />
    <ConfirmDialog bind:open={trashOpen} title="Mettre ce nid à la corbeille ?" message="Le nid, ses visites et ses poussins seront restaurables pendant 90 jours." confirmLabel="Mettre à la corbeille" danger onconfirm={trash} />
  {/if}
</div>

<style>
  .screen {
    display: grid;
    gap: var(--space-4);
  }
  .head {
    display: flex;
    align-items: flex-start;
    justify-content: space-between;
    gap: var(--space-4);
    flex-wrap: wrap;
  }
  .title {
    display: grid;
    gap: var(--space-1);
    min-width: 0;
  }
  .line {
    display: flex;
    align-items: center;
    gap: var(--space-3);
    flex-wrap: wrap;
  }
  h1 {
    font: var(--title-md);
  }
  .insee {
    font: var(--text-xs);
  }
  .meta {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    font: var(--text-sm);
  }
  .next {
    margin-top: var(--space-1);
    font: var(--text-sm);
  }
  .next .muted {
    margin-right: var(--space-1);
  }
  .actions {
    display: flex;
    gap: var(--space-2);
    flex-wrap: wrap;
  }
  .cols {
    display: grid;
    grid-template-columns: minmax(0, 1fr) 340px;
    gap: var(--space-6);
    align-items: start;
  }
  .main {
    min-width: 0;
  }
  .stack {
    display: grid;
    gap: var(--space-6);
  }
  .side {
    display: grid;
    gap: var(--space-3);
  }
  .map h2 {
    margin-bottom: var(--space-2);
  }
  .card {
    padding: var(--space-3) var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  h2 {
    margin-bottom: var(--space-2);
    font: var(--text-xs);
    font-weight: 600;
    letter-spacing: 0.04em;
    text-transform: uppercase;
    color: var(--text-muted);
  }
  .remarks {
    font: var(--text-sm);
    white-space: pre-wrap;
  }
  .contact {
    font: var(--text-md);
    font-weight: 500;
  }
  .facts {
    display: grid;
    grid-template-columns: 8.5rem 1fr;
    gap: var(--space-1) var(--space-3);
    font: var(--text-sm);
  }
  .facts dt {
    color: var(--text-muted);
  }
  .facts dd {
    min-width: 0;
    overflow-wrap: anywhere;
  }
  .warn {
    margin-top: var(--space-2);
    padding: var(--space-1) var(--space-2);
    border-radius: var(--radius-control);
    background: var(--warning-surface);
    color: var(--warning-text);
    font: var(--text-xs);
  }
  .thumbs {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
  }
  .status-title {
    margin: var(--space-4) 0 var(--space-2);
    font: var(--text-xs);
    font-weight: 600;
    letter-spacing: 0.04em;
    text-transform: uppercase;
    color: var(--text-muted);
  }
  .history {
    display: grid;
    gap: var(--space-2);
    margin: 0;
    padding: 0;
    list-style: none;
    font: var(--text-sm);
  }
  .history li {
    display: grid;
    gap: 1px;
    padding-bottom: var(--space-2);
    border-bottom: 1px solid var(--border);
  }
  @media (max-width: 1279px) {
    .cols {
      grid-template-columns: minmax(0, 1fr);
    }
  }
</style>
