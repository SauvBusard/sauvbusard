<script lang="ts">
  import PencilIcon from '@lucide/svelte/icons/pencil';
  import PentagonIcon from '@lucide/svelte/icons/pentagon';
  import PlusIcon from '@lucide/svelte/icons/plus';
  import Trash2Icon from '@lucide/svelte/icons/trash-2';
  import UploadIcon from '@lucide/svelte/icons/upload';
  import UsersIcon from '@lucide/svelte/icons/users';
  import XIcon from '@lucide/svelte/icons/x';
  import { href } from '../../app/router.svelte';
  import { invalidate, useQuery } from '../../lib/data';
  import { GRADE_LABEL } from '../../lib/session/grades';
  import Badge from '../../lib/ui/Badge.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import Combobox from '../../lib/ui/Combobox.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import FileDrop from '../../lib/ui/FileDrop.svelte';
  import { formatInt } from '../../lib/ui/format';
  import IconButton from '../../lib/ui/IconButton.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import TextField from '../../lib/ui/TextField.svelte';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { adminMessage, createSector, deleteSector, getSectors, getUser, getUsers, renameSector, setRole, type AdminUser, type SectorFeature } from './api';
  import Confirm from './Confirm.svelte';
  import { GeoJsonError, MAX_NAME, nameFor, parseGeoJson, type Candidate, type ParsedGeoJson } from './geojson';
  import SectorEditor from './SectorEditor.svelte';
  import SectorMap from './SectorMap.svelte';
  import { seasonCount, seasonHeader } from './season';
  import { TID } from './testids';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import './admin.css';

  const sectors = useQuery(
    () => 'admin/sectors',
    (signal) => getSectors(signal),
  );
  const coordinators = useQuery(
    () => 'admin/users?responsables',
    async (signal) => (await getUsers({ status: 'active', limit: 500, sort: 'pseudonym' }, signal)).items.filter((u) => u.coordinator_sector_ids.length),
  );

  const features = $derived(sectors.data?.features ?? []);
  const byPseudonym = $derived(new Map((coordinators.data ?? []).map((u) => [u.pseudonym, u])));
  let selected = $state<string | null>(null);

  let editor = $state<{ sector: SectorFeature | null } | null>(null);
  let importOpen = $state(false);
  let parsed = $state<ParsedGeoJson | null>(null);
  let fileError = $state<string | null>(null);
  let fileName = $state('');
  let nameKey = $state('');
  let importBusy = $state(false);
  let importError = $state<string | null>(null);

  const names = $derived(parsed ? parsed.candidates.map((c, i) => nameFor(c, nameKey || null, i)) : []);
  const previewShapes = $derived(parsed ? parsed.candidates.map((c, i) => ({ id: `preview-${i}`, name: names[i]!, geometry: c.geometry })) : []);

  function resetImport() {
    parsed = null;
    fileError = null;
    fileName = '';
    nameKey = '';
    importError = null;
  }

  async function onFiles(files: File[]) {
    resetImport();
    const file = files[0];
    if (!file) return;
    fileName = file.name;
    try {
      const result = parseGeoJson(await file.text(), file.size);
      parsed = result;
      nameKey = result.keys.includes('nom') ? 'nom' : result.keys.includes('name') ? 'name' : (result.keys[0] ?? '');
    } catch (e) {
      fileError = e instanceof GeoJsonError ? e.message : 'Lecture du fichier impossible.';
    }
  }

  async function saveImport() {
    if (!parsed) return;
    importBusy = true;
    importError = null;
    const failed: string[] = [];
    let created = 0;
    for (const [i, c] of parsed.candidates.entries()) {
      try {
        await createSector(names[i]!, c.geometry);
        created++;
      } catch (e) {
        failed.push(`${names[i]} : ${adminMessage(e)}`);
      }
    }
    importBusy = false;
    await invalidate('admin');
    if (failed.length) {
      importError = `${created} créé${created > 1 ? 's' : ''}, ${failed.length} en échec. ${failed.join(' ')}`;
      return;
    }
    toast(`${created} secteur${created > 1 ? 's' : ''} importé${created > 1 ? 's' : ''}.`, { tone: 'success' });
    importOpen = false;
    resetImport();
  }

  let editing = $state<string | null>(null);
  let draft = $state('');
  let renameBusy = $state(false);
  let renameError = $state<string | null>(null);

  function startRename(f: SectorFeature) {
    editing = f.id;
    draft = f.properties.name;
    renameError = null;
  }

  async function saveRename(f: SectorFeature) {
    const name = draft.trim();
    if (!name || name.length > MAX_NAME) {
      renameError = `Le nom doit comporter de 1 à ${MAX_NAME} caractères.`;
      return;
    }
    renameBusy = true;
    try {
      await renameSector(f.id, name);
      editing = null;
      await invalidate('admin');
      toast('Secteur renommé.', { tone: 'success' });
    } catch (e) {
      renameError = adminMessage(e);
    } finally {
      renameBusy = false;
    }
  }

  let removing = $state<SectorFeature | null>(null);
  let removeOpen = $state(false);
  let removeBusy = $state(false);
  let removeError = $state<string | null>(null);
  let removeDialog = $state<ReturnType<typeof Confirm>>();

  async function confirmRemove() {
    if (!removing) return;
    removeBusy = true;
    removeError = null;
    try {
      await deleteSector(removing.id);
      if (selected === removing.id) selected = null;
      await invalidate('admin');
      toast('Secteur supprimé.', { tone: 'success' });
      removeDialog?.close();
    } catch (e) {
      removeError = adminMessage(e);
    } finally {
      removeBusy = false;
    }
  }

  let coordFor = $state<SectorFeature | null>(null);
  let coordOpen = $state(false);
  let candidates = $state<AdminUser[]>([]);
  let candidate = $state<string | null>(null);
  let coordBusy = $state(false);
  let coordError = $state<string | null>(null);

  const liveFor = $derived(coordFor ? (features.find((f) => f.id === coordFor!.id) ?? coordFor) : null);
  const options = $derived(
    candidates
      .filter((u) => u.role !== 'observer' && !(liveFor?.properties.coordinator_pseudonyms ?? []).includes(u.pseudonym))
      .map((u) => ({ value: u.id, label: u.pseudonym, hint: GRADE_LABEL[u.role] })),
  );

  async function openCoordinators(f: SectorFeature) {
    coordFor = f;
    coordOpen = true;
    coordError = null;
    candidate = null;
    try {
      candidates = (await getUsers({ status: 'active', limit: 500, sort: 'pseudonym' })).items;
    } catch (e) {
      coordError = adminMessage(e);
    }
  }

  async function addCoordinator() {
    if (!coordFor || !candidate) return;
    coordBusy = true;
    coordError = null;
    try {
      const user = await getUser(candidate);
      await setRole(user.id, user.role, [...new Set([...user.coordinator_sector_ids, coordFor.id])]);
      candidate = null;
      await invalidate('admin');
      toast(`${user.pseudonym} est responsable du secteur ${coordFor.properties.name}.`, { tone: 'success' });
    } catch (e) {
      coordError = adminMessage(e);
    } finally {
      coordBusy = false;
    }
  }

  async function removeCoordinator(pseudonym: string) {
    const known = byPseudonym.get(pseudonym);
    if (!coordFor || !known) {
      coordError = 'Utilisateur introuvable : rechargez la page.';
      return;
    }
    coordBusy = true;
    coordError = null;
    try {
      const user = await getUser(known.id);
      const rest = user.coordinator_sector_ids.filter((id) => id !== coordFor!.id);
      await setRole(user.id, user.role, rest);
      await invalidate('admin');
    } catch (e) {
      coordError = adminMessage(e);
    } finally {
      coordBusy = false;
    }
  }
</script>

<section class="adm-page" data-testid={TID.sectors.screen}>
  {#if editor}
    <SectorEditor sectors={features} editing={editor.sector} onclose={() => (editor = null)} />
  {:else}
  <PageHead title="Secteurs">
    {sectors.data ? `${formatInt(features.length)} secteur${features.length > 1 ? 's' : ''} · ` : ''}Un secteur est une zone : dessinée sur la carte, ou formée de départements ou de communes.
    {#snippet actions()}
      <Button variant="primary" icon={PlusIcon} onclick={() => (editor = { sector: null })} testid={TID.sectors.create}>Nouveau secteur</Button>
    {/snippet}
  </PageHead>

  {#if sectors.error}
    <ErrorState title="Secteurs indisponibles" message={adminMessage(sectors.error)} onretry={() => sectors.refresh()} />
  {:else if !sectors.data}
    <Skeleton variant="rows" rows={5} />
  {:else if features.length === 0}
    <EmptyState title="Aucun secteur" text="Créez un secteur en dessinant sa zone sur la carte, ou en choisissant des départements ou des communes.">
      {#snippet action()}<Button variant="primary" icon={PlusIcon} onclick={() => (editor = { sector: null })}>Nouveau secteur</Button>{/snippet}
    </EmptyState>
  {:else}
    <div class="split">
      <SectorMap
        testid={TID.sectors.map}
        shapes={features.map((f) => ({ id: f.id, name: f.properties.name, geometry: f.geometry as never }))}
        {selected}
        onselect={(id) => (selected = id)}
      />
      <div class="sb-table-wrap">
        <table class="sb-table" aria-label="Secteurs">
          <thead>
            <tr><th>Nom</th><th>Responsables</th><th class="num">{seasonHeader(features)}</th><th><span class="sr-only">Actions</span></th></tr>
          </thead>
          <tbody>
            {#each features as f (f.id)}
              <tr data-active={selected === f.id} data-testid={TID.sectors.row(f.id)}>
                <td class="name">
                  {#if editing === f.id}
                    <form
                      class="rename"
                      onsubmit={(e) => {
                        e.preventDefault();
                        void saveRename(f);
                      }}
                    >
                      <TextField label="Nom du secteur" hideLabel bind:value={draft} maxlength={MAX_NAME} error={renameError} testid={TID.sectors.renameInput(f.id)} data-autofocus />
                      <Button size="sm" variant="primary" type="submit" loading={renameBusy} testid={TID.sectors.renameSave(f.id)}>Enregistrer</Button>
                      <Button size="sm" onclick={() => (editing = null)}>Annuler</Button>
                    </form>
                  {:else}
                    <button class="rowlink" onclick={() => (selected = f.id)}>{f.properties.name}</button>
                    <div class="zone muted" data-testid={TID.sectors.zoneLabel(f.id)}>{f.properties.zone_label}</div>
                  {/if}
                </td>
                <td>
                  <div class="coords">
                    {#each f.properties.coordinator_pseudonyms as p (p)}
                      {#if byPseudonym.has(p)}<a href={href(`/admin/utilisateurs/${byPseudonym.get(p)!.id}`)}>{p}</a>{:else}<span>{p}</span>{/if}
                    {:else}
                      <span class="muted">Aucun</span>
                    {/each}
                  </div>
                </td>
                <td class="num tnum" data-testid={TID.sectors.seasonCount(f.id)}>{seasonCount(f)}</td>
                <td class="act">
                  <span class="row-actions">
                    <IconButton icon={PentagonIcon} label="Modifier la zone de {f.properties.name}" size="sm" onclick={() => (editor = { sector: f })} testid={TID.sectors.edit(f.id)} />
                    <IconButton icon={UsersIcon} label="Responsables de {f.properties.name}" size="sm" onclick={() => openCoordinators(f)} testid={TID.sectors.coordinators(f.id)} />
                    <IconButton icon={PencilIcon} label="Renommer {f.properties.name}" size="sm" onclick={() => startRename(f)} testid={TID.sectors.rename(f.id)} />
                    <IconButton
                      icon={Trash2Icon}
                      label="Supprimer {f.properties.name}"
                      size="sm"
                      onclick={() => {
                        removing = f;
                        removeError = null;
                        removeOpen = true;
                      }}
                      testid={TID.sectors.delete(f.id)}
                    />
                  </span>
                </td>
              </tr>
            {/each}
          </tbody>
        </table>
      </div>
    </div>
  {/if}

  <details class="advanced" data-testid={TID.sectors.advanced}>
    <summary>Avancé : importer un fichier GeoJSON</summary>
    <p class="muted">Pour reprendre des polygones préparés dans un autre logiciel. Chaque polygone du fichier devient un secteur ; vous pourrez ensuite en ajuster la zone sur la carte.</p>
    <Button icon={UploadIcon} onclick={() => (importOpen = true)} testid={TID.sectors.import}>Importer un GeoJSON</Button>
  </details>
  {/if}
</section>

<Dialog bind:open={importOpen} title="Importer un GeoJSON" description="Les polygones du fichier deviennent des secteurs. Le fichier n’est lu que dans votre navigateur." width={760} busy={importBusy} onclose={resetImport}>
  <div class="import">
    <FileDrop label="Fichier GeoJSON" accept=".geojson,.json,application/geo+json,application/json" prompt="Déposez un fichier .geojson ici ou" error={fileError} onfiles={onFiles} testid={TID.sectors.importFile} />
    {#if parsed}
      <p class="muted">{fileName} · {formatInt(parsed.candidates.length)} secteur{parsed.candidates.length > 1 ? 's' : ''} détecté{parsed.candidates.length > 1 ? 's' : ''}</p>
      <Select
        label="Propriété du nom"
        bind:value={nameKey}
        options={[...parsed.keys.map((k) => ({ value: k, label: k })), { value: '', label: 'Aucune (Secteur 1, Secteur 2…)' }]}
        testid={TID.sectors.nameProperty}
      />
      <SectorMap
        compact
        label="Aperçu de l’import"
        shapes={features.map((f) => ({ id: f.id, name: f.properties.name, geometry: f.geometry as never }))}
        preview={previewShapes}
      />
      <ul class="names">
        {#each names as n, i (i)}<li><Badge tone="info">{n}</Badge></li>{/each}
      </ul>
      <p class="muted">L’enregistrement recalcule le secteur de toutes les observations et de tous les nids.</p>
    {/if}
    {#if importError}<Banner tone="error">{importError}</Banner>{/if}
  </div>
  {#snippet footer()}
    <Button disabled={importBusy} onclick={() => (importOpen = false)}>Annuler</Button>
    <Button variant="primary" disabled={!parsed} loading={importBusy} onclick={saveImport} testid={TID.sectors.importSave}>Enregistrer</Button>
  {/snippet}
</Dialog>

<Confirm
  bind:this={removeDialog}
  bind:open={removeOpen}
  title="Supprimer le secteur {removing?.properties.name ?? ''}"
  consequence="Les observations et les nids de ce secteur n’auront plus de secteur et ses responsables perdront leur accès exact à ce secteur. La suppression du secteur est irréversible : il faudra réimporter son polygone."
  confirmLabel="Supprimer le secteur"
  danger
  typed={removing?.properties.name}
  busy={removeBusy}
  error={removeError}
  onconfirm={confirmRemove}
/>

<Dialog bind:open={coordOpen} title="Responsables de {liveFor?.properties.name ?? ''}" description="Un responsable de secteur suit et modifie les nids de ses secteurs et voit les contacts des agriculteurs. Il faut un grade au moins égal à observateur confirmé." width={520} busy={coordBusy}>
  <div class="coord" data-testid="{TID.sectors.coordinators(liveFor?.id ?? '')}.dialog">
    <div class="add">
      <Combobox label="Ajouter un responsable" bind:value={candidate} {options} placeholder="Pseudonyme d’un compte actif" testid={TID.sectors.coordinatorAdd(liveFor?.id ?? '')} />
      <Button variant="primary" disabled={!candidate} loading={coordBusy} onclick={addCoordinator} testid="{TID.sectors.coordinators(liveFor?.id ?? '')}.submit">Ajouter</Button>
    </div>
    <ul class="current">
      {#each liveFor?.properties.coordinator_pseudonyms ?? [] as p (p)}
        <li>
          <span class="mono">{p}</span>
          <IconButton icon={XIcon} label="Retirer {p}" size="sm" disabled={coordBusy} onclick={() => removeCoordinator(p)} testid={TID.sectors.coordinatorRemove(liveFor?.id ?? '', p)} />
        </li>
      {:else}
        <li class="muted">Aucun responsable pour ce secteur.</li>
      {/each}
    </ul>
    {#if coordError}<p class="adm-danger" role="alert">{coordError}</p>{/if}
  </div>
  {#snippet footer()}
    <Button onclick={() => (coordOpen = false)}>Fermer</Button>
  {/snippet}
</Dialog>

<style>
  .split {
    display: grid;
    grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
    gap: var(--space-4);
    align-items: start;
  }
  @media (max-width: 1100px) {
    .split {
      grid-template-columns: 1fr;
    }
  }
  .name {
    min-width: 16ch;
  }
  .zone {
    font: var(--text-sm);
  }
  .advanced {
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    padding: var(--space-3) var(--space-4);
    background: var(--surface);
  }
  .advanced summary {
    cursor: pointer;
    font-weight: 600;
  }
  .advanced p {
    margin: var(--space-2) 0;
  }
  .coords {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-1) var(--space-3);
    align-items: center;
    padding-block: var(--space-1);
  }
  .coords a {
    color: var(--text);
  }
  .row-actions {
    display: inline-flex;
    gap: var(--space-1);
  }
  .rename {
    display: flex;
    gap: var(--space-2);
    align-items: flex-start;
    padding-block: var(--space-1);
  }
  .import {
    display: grid;
    gap: var(--space-3);
  }
  .names {
    display: flex;
    flex-wrap: wrap;
    gap: var(--space-2);
    list-style: none;
    margin: 0;
    padding: 0;
  }
  .coord {
    display: grid;
    gap: var(--space-4);
    min-height: 340px;
    align-content: start;
  }
  .current {
    list-style: none;
    margin: 0;
    padding: 0;
    display: grid;
    gap: var(--space-1);
  }
  .current li {
    display: flex;
    align-items: center;
    justify-content: space-between;
    padding: 0 var(--space-2);
    min-height: var(--control-h);
    border: 1px solid var(--border);
    border-radius: var(--radius-control);
  }
  .add {
    display: grid;
    grid-template-columns: 1fr auto;
    gap: var(--space-2);
    align-items: end;
  }
</style>
