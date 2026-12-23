<script lang="ts">
  import { useQuery } from '../../lib/data';
  import {
    TEMPLATE_MAX_BYTES,
    XLSX_TYPE,
    getNationalTemplates,
    templateFileError,
    templateUploadMessage,
    uploadNationalTemplate,
  } from '../../lib/export/national';
  import Banner from '../../lib/ui/Banner.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import FileDrop from '../../lib/ui/FileDrop.svelte';
  import PageHead from '../../lib/ui/PageHeader.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import { formatBytes, formatDateTime, formatInt } from '../../lib/ui/format';
  import { toast } from '../../lib/ui/toasts.svelte';
  import { adminMessage } from './api';
  import { TID } from './testids';
  import './admin.css';

  const query = useQuery(() => 'admin/national-template', (s) => getNationalTemplates(s));
  const current = $derived(query.data?.current ?? null);
  let busy = $state(false);
  let error = $state<string | null>(null);

  async function onfiles(files: File[]) {
    const file = files[0];
    if (!file || busy) return;
    error = templateFileError(file);
    if (error) return;
    busy = true;
    try {
      const stored = await uploadNationalTemplate(file);
      toast(`Modèle national importé (version ${formatInt(stored.version)}).`, { tone: 'success' });
      await query.refresh();
    } catch (e) {
      error = templateUploadMessage(e);
    } finally {
      busy = false;
    }
  }
</script>

<section class="adm-page" data-testid={TID.template.screen}>
  <PageHead
    title="Modèle Excel national"
    lead="Le classeur national officiel du suivi des busards, importé une fois par saison. Les exports au format national le remplissent avec les fiches de nid ; il n’est jamais diffusé tel quel."
  />

  {#if query.error && !query.data}
    <ErrorState title="Modèle indisponible" message={adminMessage(query.error)} onretry={() => query.refresh()} />
  {:else if query.data}
    <div class="adm-card block" data-testid={TID.template.current}>
      <h2>Modèle en service</h2>
      {#if current}
        <dl class="adm-dl tnum">
          <dt>Version</dt><dd>{formatInt(current.version)}</dd>
          <dt>Fichier</dt><dd>{current.filename}</dd>
          <dt>Taille</dt><dd>{formatBytes(current.bytes)}</dd>
          <dt>Année du classeur</dt><dd>{current.template_year ?? 'Non lue'}</dd>
          <dt>Importé le</dt><dd>{formatDateTime(current.uploaded_at)}</dd>
        </dl>
      {:else}
        <p class="muted" data-testid={TID.template.empty}>Aucun modèle national importé : l’export au format national est indisponible pour tous.</p>
      {/if}
    </div>

    <div class="adm-card block">
      <h2>Importer une nouvelle version</h2>
      {#if error}<Banner tone="error" testid={TID.template.error}>{error}</Banner>{/if}
      <FileDrop
        label="Classeur national (.xlsx)"
        accept={`.xlsx,${XLSX_TYPE}`}
        prompt="Déposez le classeur national ici ou"
        help={`${formatBytes(TEMPLATE_MAX_BYTES)} au plus. Il doit contenir les feuilles Données, bordereaux_de_nid, Commune, Département et fiche_nid_N1 à fiche_nid_N30. La nouvelle version remplace la précédente pour les exports ; les anciennes restent listées.`}
        disabled={busy}
        testid={TID.template.file}
        {onfiles}
      />
      {#if busy}<p class="muted">Vérification et import du classeur…</p>{/if}
    </div>

    <div class="adm-card block" data-testid={TID.template.versions}>
      <h2>Versions importées</h2>
      {#if query.data.versions.length}
        <table>
          <thead><tr><th scope="col">Version</th><th scope="col">Fichier</th><th scope="col">Année</th><th scope="col" class="num">Taille</th><th scope="col">Importé le</th><th scope="col">Par</th></tr></thead>
          <tbody>
            {#each query.data.versions as v (v.id)}
              <tr data-testid={TID.template.version(v.version)}>
                <td class="tnum">{formatInt(v.version)}{#if current?.id === v.id}<span class="muted"> · en service</span>{/if}</td>
                <td>{v.filename}</td>
                <td class="tnum">{v.template_year ?? '–'}</td>
                <td class="num">{formatBytes(v.bytes)}</td>
                <td class="tnum">{formatDateTime(v.uploaded_at)}</td>
                <td>{v.uploaded_by_pseudonym ?? 'Compte supprimé'}</td>
              </tr>
            {/each}
          </tbody>
        </table>
      {:else}
        <p class="muted">Aucune version.</p>
      {/if}
    </div>
  {:else}
    <Skeleton variant="rows" rows={4} />
  {/if}
</section>

<style>
  .block {
    display: grid;
    gap: var(--space-3);
    padding: var(--space-4);
  }
  h2 {
    font: var(--title-sm);
    font-weight: 600;
  }
  table {
    width: 100%;
    border-collapse: collapse;
    font-size: var(--row-font);
  }
  th,
  td {
    height: var(--row-h);
    padding: 0 var(--row-pad);
    border-bottom: 1px solid var(--border);
    text-align: left;
    white-space: nowrap;
  }
  th {
    color: var(--text-muted);
    font-weight: 600;
  }
  .num {
    text-align: right;
  }
</style>
