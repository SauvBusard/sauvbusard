<script lang="ts">
  import { communeNameOf, departementLabel } from './commune';
  import ExpandIcon from '@lucide/svelte/icons/maximize-2';
  import { sectorName } from '../../lib/table/sectors.svelte';
  import CopyIcon from '@lucide/svelte/icons/copy';
  import EllipsisIcon from '@lucide/svelte/icons/ellipsis';
  import FlagIcon from '@lucide/svelte/icons/flag';
  import NavigationIcon from '@lucide/svelte/icons/navigation';
  import PencilIcon from '@lucide/svelte/icons/pencil';
  import SmartphoneIcon from '@lucide/svelte/icons/smartphone';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import UserXIcon from '@lucide/svelte/icons/user-x';
  import { closePanel, setPanelTitle } from '../../app/panel';
  import { href, navigate } from '../../app/router.svelte';
  import { api } from '../../lib/api';
  import { lightboxItems, openLightbox } from '../../lib/media';
  import { useQuery } from '../../lib/data';
  import { fieldLabel } from '../../lib/glossary';
  import ListValue from '../../lib/glossary/ListValue.svelte';
  import { session } from '../../lib/session/index.svelte';
  import { viewerOf } from '../../lib/table/access';
  import { fullReference, labelOf, loadFullReference, speciesLabel } from '../../lib/table/reference.svelte';
  import Badge from '../../lib/ui/Badge.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import { formatDate, formatInt } from '../../lib/ui/format';
  import { intentOfKey, settleIntent, type RecordIntent } from '../../lib/ui/intent';
  import { isTypingTarget } from '../../lib/ui/keys';
  import Menu, { type MenuItem } from '../../lib/ui/Menu.svelte';
  import QrCode from '../../lib/ui/QrCode.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import SpeciesDot from '../../lib/ui/SpeciesDot.svelte';
  import StatusPill from '../../lib/ui/StatusPill.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { openReportDialog, toggleBlock } from '../moderation';
  import { directionsUrl, geoUri } from '../observations/geo';
  import { deleteRecord } from './edit';
  import { buildTimeline, countLabel, nextAction, sortedVisits } from './lifecycle';
  import { nestAuthor, nestPermissions, nestView } from './privacy';
  import { TID } from './testids';
  import Thumb from './Thumb.svelte';
  import TimelineStrip from './TimelineStrip.svelte';
  import type { NestDetailRecord } from './types';

  let { id }: { id: string } = $props();

  const viewer = $derived(viewerOf(session.me));
  const query = useQuery(
    () => `nests/${id}`,
    (signal) => api<NestDetailRecord>(`/nests/${id}`, { signal }),
  );
  const nest = $derived(query.data ? nestView(query.data, viewer) : null);
  const can = $derived(nest ? nestPermissions(nest, viewer) : null);
  let communeName = $state<string | null | undefined>(undefined);
  $effect(() => {
    const insee = nest?.commune_insee ?? null;
    communeName = undefined;
    void communeNameOf(insee).then((name) => {
      if ((nest?.commune_insee ?? null) === insee) communeName = name;
    });
  });
  const milestones = $derived(nest ? buildTimeline(nest).filter((e) => e.kind !== 'visit') : []);
  const visits = $derived(nest ? sortedVisits(nest.visits).reverse().slice(0, 3) : []);

  let phoneOpen = $state(false);
  let trashOpen = $state(false);

  $effect(() => {
    void loadFullReference();
  });

  $effect(() => {
    if (!nest) return;
    setPanelTitle({ kind: 'nest', id }, nest.national_code ?? 'Nid sans code', `Saison ${nest.season_year} · ${labelOf(fullReference.value?.nest_types, nest.nest_type)}`);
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
    openLightbox(lightbox, index, { origin });
  }

  const geo = $derived(nest ? geoUri(nest) : null);
  const directions = $derived(nest ? directionsUrl(nest) : null);
  const fullPath = $derived(`/nids/${id}`);
  const canBlock = $derived(!!nest?.author_id && nest.author_id !== viewer?.id && !nest.author_hidden);

  function copyLink() {
    void navigator.clipboard?.writeText(`${window.location.origin}${href(fullPath)}`).then(() => toast('Lien copié.', { tone: 'success' }));
  }

  async function trash() {
    const outcome = await deleteRecord('nest', id);
    if (!outcome.ok) {
      toast(outcome.message ?? 'Suppression impossible.', { tone: 'error' });
      return;
    }
    closePanel();
  }

  const items = $derived<MenuItem[]>([
    { id: 'report', label: 'Signaler', icon: FlagIcon, testid: TID.panelReport, onselect: () => void openReportDialog({ type: 'nest', id, authorId: nest?.author_id, label: nest?.national_code ?? 'Nid' }) },
    ...(canBlock ? [{ id: 'block', label: 'Masquer cet utilisateur', icon: UserXIcon, testid: TID.panelBlock, onselect: () => void toggleBlock(nest!.author_id!) } satisfies MenuItem] : []),
    { id: 'copy', label: 'Copier le lien', icon: CopyIcon, testid: TID.panelCopyLink, onselect: copyLink },
    ...(geo ? [{ id: 'phone', label: 'Envoyer au téléphone', icon: SmartphoneIcon, testid: TID.panelSendToPhone, onselect: () => (phoneOpen = true) } satisfies MenuItem] : []),
    ...(can?.trash ? [{ id: 'trash', label: 'Mettre à la corbeille', icon: Trash2Icon, danger: true, separatorBefore: true, shortcut: 'Delete', testid: TID.panelTrash, onselect: () => (trashOpen = true) } satisfies MenuItem] : []),
  ]);

  let pending = $state<RecordIntent | null>(null);

  $effect(() => {
    void id;
    pending = null;
  });

  $effect(() => {
    if (!pending) return;
    const outcome = settleIntent(pending, can, !!query.error && !query.data);
    if (outcome === 'wait') return;
    const intent = pending;
    pending = null;
    if (outcome !== 'run') return;
    if (intent === 'edit') navigate(`${fullPath}?onglet=form`);
    else trashOpen = true;
  });

  function onkeydown(event: KeyboardEvent) {
    if (isTypingTarget(event.target) || event.ctrlKey || event.metaKey || event.altKey) return;
    const intent = intentOfKey(event.key);
    if (!intent) return;
    event.preventDefault();
    pending = intent;
  }
</script>

<svelte:window {onkeydown} />

<div class="root" data-testid={TID.panel}>
  {#if query.error && !query.data}
    <ErrorState title="Nid indisponible" message="Le nid n’a pas pu être chargé." onretry={() => void query.refresh()} />
  {:else if !nest || !can}
    <div class="pad"><Skeleton variant="rows" rows={6} /></div>
  {:else}
    <div class="scroll">
      <section class="head">
        <div class="line">
          <StatusPill code={nest.status} species={nest.species} testid={TID.panelStatus} />
        </div>
        <p class="sub">
          <SpeciesDot code={nest.species} />
        </p>
        <p class="sub muted">
          {#if can.authorHidden}
            <span data-testid={TID.panelAuthorHidden}>{nestAuthor(nest)}</span>
          {:else}
            <span data-testid={TID.panelAuthor}>{nestAuthor(nest)}</span>
          {/if}
          · modifié le {formatDate(nest.updated_at)}
        </p>
        <div class="badges">
          {#if nest.under_review}<Badge tone="warning">En cours d’examen</Badge>{/if}
        </div>
        <p class="action"><span class="muted">Action conseillée</span> {nextAction(nest.status)}</p>
      </section>

      {#if milestones.length}
        <section>
          <h3>Chronologie</h3>
          <TimelineStrip events={milestones} compact testid={TID.panelTimeline} />
        </section>
      {/if}

      <section>
        <h3>Lieu</h3>
        <dl>
          <dt>Lieu-dit</dt><dd>{nest.lieu_dit ?? '–'}</dd>
          <dt>Commune</dt><dd>{#if !nest.commune_insee}–{:else if communeName}{communeName} <small class="insee muted">INSEE {nest.commune_insee}</small>{:else if communeName === null}Commune non trouvée <small class="insee muted">(INSEE {nest.commune_insee})</small>{/if}</dd>
          <dt>Département</dt><dd>{departementLabel(nest.departement_code)}</dd>
          <dt>Secteur</dt><dd>{sectorName(nest.sector_id)}</dd>
          {#if nest.local_code}<dt>{fieldLabel('local_code')}</dt><dd>{nest.local_code}</dd>{/if}
        </dl>
      </section>

      {#if can.farmerContact && nest.farmer_contact}
        <section data-testid={TID.panelFarmerContact}>
          <h3>Contact agriculteur</h3>
          <p class="contact">{nest.farmer_contact}</p>
          <p class="help muted">Donnée personnelle : visible de l’auteur, des responsables du secteur, des manageurs de données et des administrateurs.</p>
        </section>
      {/if}

      <section>
        <h3>Suivi</h3>
        <dl>
          <dt>Nid localisé</dt><dd class="tnum">{formatDate(nest.nest_found_on)}</dd>
          <dt>Envol prévu</dt><dd class="tnum">{formatDate(nest.fledging_on)}</dd>
          <dt>Moisson</dt><dd class="tnum">{formatDate(nest.harvest_on)}</dd>
          <dt>{fieldLabel('habitat')}</dt><dd><ListValue list="habitat" code={nest.habitat} /></dd>
          <dt>{fieldLabel('protection_method')}</dt><dd><ListValue list="protection_method" code={nest.protection_method} /></dd>
          <dt>Accord agriculteur</dt><dd>{labelOf(fullReference.value?.farmer_agreements, nest.farmer_agreement)}</dd>
          <dt>Œufs</dt><dd class="tnum">{nest.eggs_count === null ? '–' : formatInt(nest.eggs_count)}</dd>
          <dt>Poussins (max)</dt><dd class="tnum">{nest.chicks_max === null ? '–' : formatInt(nest.chicks_max)}</dd>
          <dt>Jeunes à l’envol</dt><dd class="tnum">{nest.fledged_total === null ? '–' : formatInt(nest.fledged_total)}</dd>
        </dl>
      </section>

      {#if visits.length}
        <section>
          <h3>Dernières visites</h3>
          <ul class="visits">
            {#each visits as v (v.id)}
              <li><span class="tnum">{formatDate(v.visited_at)}</span> <span class="muted">{v.eggs_seen === null ? '–' : countLabel(v.eggs_seen, 'œuf')} · {v.chicks_seen === null ? '–' : countLabel(v.chicks_seen, 'poussin')}</span></li>
            {/each}
          </ul>
        </section>
      {/if}

      {#if nest.photos.length}
        <section>
          <h3>Photos {nest.photos.length}</h3>
          <div class="thumbs">
            {#each nest.photos.slice(0, 6) as photo, i (photo.id)}
              <Thumb url={photo.url_thumb} alt="Photo du nid {i + 1}" testid={TID.panelPhoto(i)} onopen={(e) => openMedia(i, e)} />
            {/each}
          </div>
        </section>
      {/if}
    </div>

    <footer>
      <Button size="sm" icon={ExpandIcon} href={href(fullPath)} testid={TID.panelOpen}>Ouvrir la fiche <span class="muted">⇧⏎</span></Button>
      {#if can.edit}
        <Button size="sm" icon={PencilIcon} href={href(`${fullPath}?onglet=form`)} testid={TID.panelEdit}>Modifier</Button>
      {/if}
      {#if directions}
        <Button size="sm" icon={NavigationIcon} onclick={() => window.open(directions, '_blank', 'noopener,noreferrer')} testid={TID.panelDirections}>Itinéraire</Button>
      {/if}
      <Menu {items} label="Plus d’actions" side="top" testid={TID.panelMore}>
        {#snippet trigger({ props })}
          <Button size="sm" icon={EllipsisIcon} aria-label="Plus d’actions" testid={TID.panelMore} {...props}></Button>
        {/snippet}
      </Menu>
    </footer>

    <Dialog bind:open={phoneOpen} title="Envoyer au téléphone" description="Scannez ce code avec l’appareil photo du téléphone pour ouvrir la position dans une application de navigation." width={360}>
      {#if geo}
        <div class="qr"><QrCode value={geo} label="Code QR de la position du nid" size={200} testid={TID.panelQr} /></div>
      {/if}
    </Dialog>
    <ConfirmDialog bind:open={trashOpen} title="Mettre ce nid à la corbeille ?" message="Le nid, ses visites et ses poussins seront restaurables pendant 90 jours." confirmLabel="Mettre à la corbeille" danger onconfirm={trash} />
  {/if}
</div>

<style>
  .insee {
    font: var(--text-xs);
  }
  .root {
    display: flex;
    flex-direction: column;
    height: 100%;
    min-height: 0;
  }
  .pad {
    padding: var(--space-4);
  }
  .scroll {
    flex: 1;
    min-height: 0;
    overflow: auto;
    padding: var(--space-4);
    display: grid;
    align-content: start;
    gap: var(--space-4);
  }
  .head {
    display: grid;
    gap: var(--space-1);
  }
  .line {
    display: flex;
    align-items: center;
    justify-content: space-between;
    gap: var(--space-2);
  }
  .sub {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    font: var(--text-sm);
  }
  .badges {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
    margin-top: var(--space-1);
  }
  .action {
    margin-top: var(--space-2);
    padding: var(--space-2) var(--space-3);
    border-radius: var(--radius-control);
    background: var(--surface-muted);
    font: var(--text-sm);
  }
  .action .muted {
    margin-right: var(--space-1);
  }
  h3 {
    font: var(--text-xs);
    font-weight: 600;
    letter-spacing: 0.04em;
    text-transform: uppercase;
    color: var(--text-muted);
    margin-bottom: var(--space-2);
  }
  dl {
    display: grid;
    grid-template-columns: 9.5rem 1fr;
    gap: var(--space-1) var(--space-3);
    font: var(--text-sm);
  }
  dt {
    color: var(--text-muted);
  }
  dd {
    min-width: 0;
    overflow-wrap: anywhere;
  }
  .contact {
    font: var(--text-md);
    font-weight: 500;
  }
  .help {
    font: var(--text-xs);
    margin-top: var(--space-1);
  }
  .visits {
    list-style: none;
    padding: 0;
    display: grid;
    gap: var(--space-1);
    font: var(--text-sm);
  }
  .thumbs {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
  }
  footer {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
    padding: var(--space-3) var(--space-4);
    border-top: 1px solid var(--border);
    background: var(--surface);
  }
  .qr {
    display: flex;
    justify-content: center;
    padding: var(--space-2) 0;
  }
</style>
