<script lang="ts">
  import CopyIcon from '@lucide/svelte/icons/copy';
  import DownloadIcon from '@lucide/svelte/icons/download';
  import EllipsisIcon from '@lucide/svelte/icons/ellipsis';
  import FilterIcon from '@lucide/svelte/icons/filter';
  import PencilIcon from '@lucide/svelte/icons/pencil';
  import PlusIcon from '@lucide/svelte/icons/plus';
  import SearchIcon from '@lucide/svelte/icons/search';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import Breadcrumbs from '../../lib/ui/Breadcrumbs.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Checkbox from '../../lib/ui/Checkbox.svelte';
  import ConfirmDialog from '../../lib/ui/ConfirmDialog.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Kbd from '../../lib/ui/Kbd.svelte';
  import Menu from '../../lib/ui/Menu.svelte';
  import Popover from '../../lib/ui/Popover.svelte';
  import SplitPane from '../../lib/ui/SplitPane.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import Tooltip from '../../lib/ui/Tooltip.svelte';
  import { openPanel } from '../panel';
  import GallerySectionsB from './GallerySectionsB.svelte';

  let dialogOpen = $state(false);
  let confirmOpen = $state(false);
  let typedOpen = $state(false);
  let ratio = $state(0.5);
  let text = $state('obs_alice');
  let checked = $state(true);
</script>

<div class="gallery">
  <header>
    <h1>Composants</h1>
    <p class="muted">Inventaire de <code>web/src/lib/ui</code> (docs/design/web.md §6), tous états. Page de développement, absente du build de production.</p>
  </header>

  <div class="grid">
    <section class="card wide">
      <h2>Button</h2>
      <div class="rows">
        <div class="row">
          <Button variant="primary" icon={PlusIcon}>Nouvelle observation</Button>
          <Button>Secondaire</Button>
          <Button variant="quiet">Discret</Button>
          <Button variant="danger" icon={Trash2Icon}>Supprimer</Button>
          <Button variant="primary" loading>Enregistrer</Button>
          <Button disabled>Désactivé</Button>
        </div>
        <div class="row">
          <Button variant="primary" size="sm">Petit principal</Button>
          <Button size="sm" icon={FilterIcon}>Filtres</Button>
          <Button size="sm" variant="quiet" icon={DownloadIcon}>Exporter</Button>
          <Button size="sm" variant="danger">Danger</Button>
          <Button size="sm" loading>Chargement</Button>
          <Button size="sm" disabled>Désactivé</Button>
        </div>
      </div>
    </section>

    <section class="card">
      <h2>IconButton, Tooltip, Kbd</h2>
      <div class="row">
        <IconButton icon={PencilIcon} label="Modifier" shortcut="e" />
        <IconButton icon={CopyIcon} label="Copier les coordonnées" />
        <IconButton icon={Trash2Icon} label="Mettre à la corbeille" shortcut="Delete" />
        <IconButton icon={SearchIcon} label="Rechercher" size="sm" />
        <IconButton icon={FilterIcon} label="Filtre actif" pressed />
        <IconButton icon={PencilIcon} label="Désactivé" disabled />
      </div>
      <div class="row">
        <Tooltip text="Infobulle au survol (500 ms) ou au focus" shortcut="Mod+K"><Button size="sm">Survolez-moi</Button></Tooltip>
      </div>
      <div class="row">
        <Kbd keys="Mod+K" /><Kbd keys="g c" /><Kbd keys="Shift+Enter" /><Kbd keys="?" /><Kbd keys="Escape" />
      </div>
    </section>

    <section class="card">
      <h2>TextField, Checkbox</h2>
      <div class="stack">
        <TextField label="Pseudonyme" bind:value={text} required help="Identifiant de connexion." />
        <TextField label="Recherche" placeholder="Marque, bague, lieu-dit…" icon={SearchIcon} />
        <TextField label="Mot de passe" type="password" value="court" error="10 caractères minimum." />
        <TextField label="Identifiant" value="019b0000-0027" mono readonly />
        <TextField label="Désactivé" value="Valeur" disabled />
        <Checkbox bind:checked label="Rester connecté" help="30&nbsp;jours sur cet ordinateur ; sinon 24&nbsp;h." />
        <Checkbox label="Indéterminé" indeterminate />
        <Checkbox label="Obligatoire" required error="Cochez pour continuer." />
        <Checkbox label="Désactivé" disabled />
      </div>
    </section>

    <section class="card">
      <h2>Menu, Popover</h2>
      <div class="row">
        <Menu
          label="Actions"
          align="start"
          items={[
            { id: 'edit', label: 'Modifier', icon: PencilIcon, shortcut: 'e', onselect: () => toast('Modifier') },
            { id: 'copy', label: 'Copier le lien', icon: CopyIcon, onselect: () => toast('Lien copié.', { tone: 'success' }) },
            { id: 'off', label: 'Indisponible', disabled: true, onselect: () => {} },
            { id: 'del', label: 'Mettre à la corbeille', icon: Trash2Icon, danger: true, separatorBefore: true, shortcut: 'Delete', onselect: () => {} },
          ]}
        >
          {#snippet trigger({ props })}<Button size="sm" iconEnd={EllipsisIcon} {...props}>Menu</Button>{/snippet}
        </Menu>
        <Popover label="Filtre espèce">
          {#snippet trigger({ toggle, expanded, controls })}
            <Button size="sm" icon={FilterIcon} onclick={toggle} aria-expanded={expanded} aria-controls={controls}>Popover</Button>
          {/snippet}
          {#snippet children({ close })}
            <div class="pop">
              <Checkbox label="Busard cendré" checked />
              <Checkbox label="Busard Saint-Martin" />
              <Button size="sm" variant="primary" onclick={close}>Appliquer</Button>
            </div>
          {/snippet}
        </Popover>
      </div>
    </section>

    <section class="card">
      <h2>Dialog, ConfirmDialog, Toast</h2>
      <div class="row">
        <Button size="sm" onclick={() => (dialogOpen = true)}>Dialogue</Button>
        <Button size="sm" onclick={() => (confirmOpen = true)}>Confirmation</Button>
        <Button size="sm" variant="danger" onclick={() => (typedOpen = true)}>Confirmation tapée</Button>
      </div>
      <div class="row">
        <Button size="sm" onclick={() => toast('Observation enregistrée.', { tone: 'success' })}>Toast</Button>
        <Button size="sm" onclick={() => toast('3 observations mises à la corbeille.', { undo: () => void toast('Restaurées.') })}>Toast avec annulation</Button>
        <Button size="sm" onclick={() => toast('Connexion impossible au serveur.', { tone: 'error' })}>Toast d’erreur</Button>
      </div>
    </section>

    <section class="card">
      <h2>Breadcrumbs, panneau</h2>
      <Breadcrumbs crumbs={[{ label: 'Terrain' }, { label: 'Nids', path: '/nids' }, { label: '26CP54528A', path: '/nids/x' }, { label: 'Visite du 12/06/2026' }]} />
      <div class="row">
        <Button size="sm" onclick={() => openPanel({ kind: 'observation', id: '019b0000-0027-7979-9962-ef0b58fa7507' })}>Ouvrir le panneau de détail</Button>
      </div>
    </section>

    <section class="card wide">
      <h2>SplitPane</h2>
      <div class="split">
        <SplitPane bind:ratio label="Partage carte et tableau">
          {#snippet first()}<div class="zone">Carte · {Math.round(ratio * 100)} %</div>{/snippet}
          {#snippet second()}<div class="zone alt">Tableau</div>{/snippet}
        </SplitPane>
      </div>
    </section>
  </div>

  <GallerySectionsB />
</div>

<Dialog bind:open={dialogOpen} title="Exporter la vue" description="Colonnes visibles, lignes filtrées (63 nids).">
  <div class="stack">
    <TextField label="Nom du fichier" value="nids-2026.csv" />
    <Checkbox label="Inclure l’en-tête" checked />
  </div>
  {#snippet footer()}
    <Button onclick={() => (dialogOpen = false)}>Annuler</Button>
    <Button variant="primary" icon={DownloadIcon} onclick={() => (dialogOpen = false)}>Exporter</Button>
  {/snippet}
</Dialog>
<ConfirmDialog
  bind:open={confirmOpen}
  title="Mettre 3 observations à la corbeille ?"
  message="Elles restent restaurables pendant 90 jours depuis la corbeille."
  confirmLabel="Mettre à la corbeille"
  danger
  onconfirm={() => void toast('3 observations mises à la corbeille.', { undo: () => {} })}
/>
<ConfirmDialog
  bind:open={typedOpen}
  title="Effacer le compte obs_bruno"
  message="Action définitive : le compte et ses jetons sont supprimés."
  confirmLabel="Effacer"
  danger
  typed="obs_bruno"
  onconfirm={() => {}}
/>

<style>
  .gallery {
    display: grid;
    gap: var(--space-6);
  }
  header {
    display: grid;
    gap: var(--space-1);
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(380px, 1fr));
    gap: var(--space-4);
  }
  .card {
    display: grid;
    gap: var(--space-3);
    align-content: start;
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .wide {
    grid-column: span 2;
  }
  h2 {
    font: var(--title-sm);
  }
  .rows,
  .stack {
    display: grid;
    gap: var(--space-3);
  }
  .row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-2);
  }
  .pop {
    display: grid;
    gap: var(--space-2);
    padding: var(--space-2);
  }
  .split {
    height: 160px;
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
    overflow: hidden;
  }
  .zone {
    display: grid;
    place-items: center;
    height: 100%;
    background: var(--surface-muted);
    color: var(--text-muted);
  }
  .zone.alt {
    background: var(--surface);
  }
</style>
