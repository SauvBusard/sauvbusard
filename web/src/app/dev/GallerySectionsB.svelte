<script lang="ts">
  import ClockIcon from '@lucide/svelte/icons/clock';
  import CheckIcon from '@lucide/svelte/icons/check';
  import Badge from '../../lib/ui/Badge.svelte';
  import Banner from '../../lib/ui/Banner.svelte';
  import Button from '../../lib/ui/Button.svelte';
  import ChartCard from '../../lib/ui/ChartCard.svelte';
  import Combobox from '../../lib/ui/Combobox.svelte';
  import CoordinateField from '../../lib/ui/CoordinateField.svelte';
  import CountPill from '../../lib/ui/CountPill.svelte';
  import DateField from '../../lib/ui/DateField.svelte';
  import EmptyState from '../../lib/ui/EmptyState.svelte';
  import ErrorState from '../../lib/ui/ErrorState.svelte';
  import FileDrop from '../../lib/ui/FileDrop.svelte';
  import Meter from '../../lib/ui/Meter.svelte';
  import NumberField from '../../lib/ui/NumberField.svelte';
  import PrecisionBadge from '../../lib/ui/PrecisionBadge.svelte';
  import ProgressBar from '../../lib/ui/ProgressBar.svelte';
  import QrCode from '../../lib/ui/QrCode.svelte';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import Select from '../../lib/ui/Select.svelte';
  import Skeleton from '../../lib/ui/Skeleton.svelte';
  import SpeciesDot from '../../lib/ui/SpeciesDot.svelte';
  import StatusPill from '../../lib/ui/StatusPill.svelte';
  import Switch from '../../lib/ui/Switch.svelte';
  import Tabs from '../../lib/ui/Tabs.svelte';
  import TextArea from '../../lib/ui/TextArea.svelte';
  import TimeField from '../../lib/ui/TimeField.svelte';
  import Tile from '../../lib/ui/Tile.svelte';
  import Timeline from '../../lib/ui/Timeline.svelte';
  import type { Coordinates } from '../../lib/ui/coordinates';

  const species = ['pygargus', 'cyaneus', 'aeruginosus', 'macrourus', 'maillardi', 'unknown'];
  const statuses = ['suspected', 'located', 'marked', 'protected', 'fledged', 'fledged_cleared', 'failed_protected', 'failed'];
  const sexes = [
    { value: 'm', label: 'Mâle' },
    { value: 'f', label: 'Femelle' },
    { value: 'c', label: 'Couple' },
    { value: 'i', label: 'Imm.' },
    { value: '?', label: '?' },
  ];
  const cultures = [
    { value: 'ble', label: 'Blé tendre d’hiver', hint: 'céréale' },
    { value: 'orge', label: 'Orge de printemps', hint: 'céréale' },
    { value: 'colza', label: 'Colza', hint: 'oléagineux' },
    { value: 'luzerne', label: 'Luzerne' },
    { value: 'epeautre', label: 'Épeautre', hint: 'céréale' },
    { value: 'tournesol', label: 'Tournesol', hint: 'oléagineux' },
  ];
  const lieux = [
    { value: '54', label: 'Meurthe-et-Moselle' },
    { value: '55', label: 'Meuse' },
    { value: '88', label: 'Vosges' },
    { value: '57', label: 'Moselle', disabled: true },
  ];

  let number = $state<number | null>(3);
  let select = $state('55');
  let combo = $state<string | null>('colza');
  let radio = $state('m');
  let radioSm = $state('f');
  let on = $state(true);
  let off = $state(false);
  let date = $state('2026-06-14');
  let time = $state('09:32');
  let notes = $state('Chasse au-dessus du colza');
  let coords = $state<Coordinates | null>({ lat: 48.68, lon: 5.89 });
  let coordsInvalid = $state<Coordinates | null>(null);
  let coordsAbroad = $state<Coordinates | null>(null);
  let tab = $state('a');
  let view = $state<'chart' | 'table'>('chart');
  let dropped = $state('');
  let banners = $state([true, true]);

  const events = [
    { date: '2026-05-02', title: 'Nid supposé', detail: 'Parcelle de blé, signalé par un agriculteur', tone: 'neutral' as const },
    { date: '2026-05-09', title: 'Nid localisé', tone: 'info' as const },
    { date: '2026-05-20', title: 'Protégé', detail: 'Enclos posé par deux bénévoles', tone: 'success' as const },
    { date: '2026-06-28', title: 'Nid en échec', detail: 'Prédation constatée', tone: 'danger' as const },
  ];
</script>

<div class="sections">
  <section class="card">
    <h2>NumberField</h2>
    <div class="grid">
      <NumberField label="Effectif" bind:value={number} min={0} step={1} />
      <NumberField label="Surface" unit="ha" value={12.5} step={0.1} required />
      <NumberField label="Distance" unit="m" value={null} help="Au mètre près" />
      <NumberField label="Hauteur" unit="cm" value={150} error="Valeur trop élevée" />
      <NumberField label="Verrouillé" unit="km" value={4} disabled />
    </div>
  </section>

  <section class="card">
    <h2>Select</h2>
    <div class="grid">
      <Select label="Département" bind:value={select} options={lieux} />
      <Select label="Département obligatoire" value="" placeholder="Choisir…" options={lieux} required help="Zone d’étude" />
      <Select label="Département" value="54" options={lieux} error="Choix non autorisé" />
      <Select label="Département" value="54" options={lieux} disabled />
      <Select label="Libellé très long" value="long" options={[{ value: 'long', label: 'Une option au libellé particulièrement long qui dépasse la largeur disponible' }]} />
    </div>
  </section>

  <section class="card">
    <h2>Combobox</h2>
    <div class="grid">
      <Combobox label="Culture" bind:value={combo} options={cultures} placeholder="Rechercher…" help="Taper pour filtrer (accents ignorés)" />
      <Combobox label="Culture obligatoire" value={null} options={cultures} required placeholder="Rechercher…" />
      <Combobox label="Culture" value={null} options={cultures} error="Culture requise" />
      <Combobox label="Culture" value="orge" options={cultures} disabled />
      <Combobox label="Sans option" value={null} options={[]} placeholder="Taper pour essayer" />
    </div>
  </section>

  <section class="card wide">
    <h2>RadioGroup</h2>
    <div class="grid radios">
      <RadioGroup label="Sexe et âge" bind:value={radio} options={sexes} />
      <RadioGroup label="Petit format" size="sm" bind:value={radioSm} options={sexes} />
      <RadioGroup label="Obligatoire" value="" options={sexes} required help="Une seule réponse" />
      <RadioGroup label="En erreur" value="" options={sexes} error="Choix requis" />
      <RadioGroup label="Désactivé" value="m" options={sexes} disabled />
      <RadioGroup label="Option inactive" value="m" options={[...sexes.slice(0, 3), { value: 'x', label: 'Inactif', disabled: true }]} />
    </div>
  </section>

  <section class="card">
    <h2>Switch</h2>
    <div class="grid">
      <Switch label="Position floutée" bind:checked={on} />
      <Switch label="Alertes par courriel" bind:checked={off} help="Une fois par jour au maximum" />
      <Switch label="Obligatoire" checked={false} required />
      <Switch label="Option en erreur" checked={false} error="Doit être activée" />
      <Switch label="Désactivé activé" checked disabled />
      <Switch label="Désactivé" checked={false} disabled />
    </div>
  </section>

  <section class="card">
    <h2>DateField</h2>
    <div class="grid">
      <DateField label="Date" bind:value={date} />
      <DateField label="Date obligatoire" value="" required help="Format jj/mm/aaaa" />
      <DateField label="Date" value="2027-01-01" error="Date dans le futur" />
      <DateField label="Date (au plus tard le 31/12/2026)" bind:value={date} max="2026-12-31" help="Flèches, PageHaut et PageBas dans le calendrier" />
      <DateField label="Date" value="2026-06-14" disabled />
    </div>
  </section>

  <section class="card">
    <h2>TimeField</h2>
    <div class="grid">
      <TimeField label="Heure" bind:value={time} />
      <TimeField label="Heure obligatoire" value="" required help="Heure locale" />
      <TimeField label="Heure" value="25:00" error="Heure invalide" />
      <TimeField label="Heure" value="09:32" disabled />
    </div>
  </section>

  <section class="card">
    <h2>TextArea</h2>
    <div class="grid">
      <TextArea label="Notes" bind:value={notes} maxlength={200} />
      <TextArea label="Notes obligatoires" value="" required help="Décrire le comportement" />
      <TextArea label="Notes" value="Texte trop court" error="Au moins 30 caractères" maxlength={200} />
      <TextArea label="Notes" value="Verrouillé" disabled />
    </div>
  </section>

  <section class="card">
    <h2>CoordinateField</h2>
    <div class="grid">
      <CoordinateField label="Position" bind:value={coords} help="Décimal, avec hémisphère ou DMS" />
      <CoordinateField label="Position obligatoire" value={null} required />
      <CoordinateField label="Position invalide" bind:value={coordsInvalid} placeholder="Essayer : 48°40'48&quot;N 5°53'24&quot;E" />
      <CoordinateField label="Hors de France" bind:value={coordsAbroad} />
      <CoordinateField label="Position" value={{ lat: 48.68, lon: 5.89 }} error="Position trop imprécise" />
      <CoordinateField label="Position" value={{ lat: 48.68, lon: 5.89 }} disabled />
    </div>
  </section>

  <section class="card">
    <h2>FileDrop</h2>
    <div class="grid">
      <FileDrop label="Médias" accept="image/*,video/*" multiple onfiles={(files) => (dropped = files.map((f) => f.name).join(', '))} help={dropped || 'Photos et vidéos'} />
      <FileDrop label="Fichier obligatoire" accept=".csv" required />
      <FileDrop label="Fichier" error="Format non pris en charge" />
      <FileDrop label="Fichier" disabled />
    </div>
  </section>

  <section class="card">
    <h2>Badge</h2>
    <div class="row">
      <Badge>Neutre</Badge>
      <Badge tone="info">Information</Badge>
      <Badge tone="success" icon={CheckIcon}>Validé</Badge>
      <Badge tone="warning" icon={ClockIcon}>En attente</Badge>
      <Badge tone="danger">Refusé</Badge>
      <Badge tone="accent">Nouveau</Badge>
      <Badge tone="info">Un libellé nettement plus long que la moyenne</Badge>
    </div>
  </section>

  <section class="card">
    <h2>CountPill</h2>
    <div class="row">
      <CountPill count={0} label="Aucun compte en attente" />
      <CountPill count={3} label="3 comptes en attente" />
      <CountPill count={42} />
      <CountPill count={99} />
      <CountPill count={150} label="150 comptes en attente" />
    </div>
  </section>

  <section class="card">
    <h2>SpeciesDot</h2>
    <div class="stack">
      {#each species as code (code)}<SpeciesDot {code} />{/each}
      <div class="row">{#each species as code (code)}<SpeciesDot {code} nameless />{/each}</div>
    </div>
  </section>

  <section class="card">
    <h2>StatusPill</h2>
    <div class="stack">
      {#each statuses as code (code)}<StatusPill {code} />{/each}
    </div>
  </section>

  <section class="card">
    <h2>PrecisionBadge</h2>
    <div class="row">
      <PrecisionBadge precision="exact" />
      <PrecisionBadge precision="blurred" />
      <PrecisionBadge precision="blurred" gridKm={10} />
    </div>
  </section>

  <section class="card">
    <h2>Tile</h2>
    <div class="grid">
      <Tile label="Couples nicheurs" value="128" />
      <Tile label="Taux d’envol" value="64 %" delta="+4 pts" trend="up" deltaTone="good" interval="IC 95 % 58–71 %" n={212} />
      <Tile label="Nids en échec" value="31" delta="+6" trend="up" deltaTone="bad" n={212} />
      <Tile label="Observations" value="1 204" delta="stable" trend="flat" />
      <Tile label="Productivité" value="1,8" delta="−0,2" trend="down" deltaTone="neutral" interval="IC 95 % 1,6–2,0" />
    </div>
  </section>

  <section class="card wide">
    <h2>ChartCard</h2>
    <div class="grid charts">
      <ChartCard
        title="Nids par statut"
        subtitle="2026 · Meuse · n = 212 · mis à jour le 21/12/2026"
        bind:view
        onexportpng={() => {}}
        onexportcsv={() => {}}
      >
        {#snippet chart()}<Skeleton variant="block" height="140px" />{/snippet}
        {#snippet table()}<p class="note">Tableau de données</p>{/snippet}
      </ChartCard>
      <ChartCard title="Sans données" subtitle="2026 · n = 0" empty onexportcsv={() => {}}>
        {#snippet chart()}<span></span>{/snippet}
        {#snippet table()}<span></span>{/snippet}
      </ChartCard>
    </div>
  </section>

  <section class="card">
    <h2>Timeline</h2>
    <Timeline label="Historique du nid" items={events} />
  </section>

  <section class="card">
    <h2>Meter</h2>
    <div class="grid">
      <Meter label="Quota de médias" value={35} />
      <Meter label="Quota de médias" value={92} high={80} text="92 % utilisés" />
      <Meter label="Vide" value={0} />
      <Meter label="Libellé particulièrement long pour tester la troncature du texte" value={60} />
    </div>
  </section>

  <section class="card">
    <h2>ProgressBar</h2>
    <div class="grid">
      <ProgressBar label="Envoi" value={0} showValue />
      <ProgressBar label="Envoi" value={45} showValue />
      <ProgressBar label="Envoi" value={100} showValue />
      <ProgressBar label="Traitement" indeterminate />
    </div>
  </section>

  <section class="card">
    <h2>QrCode</h2>
    <div class="row">
      <QrCode value="otpauth://totp/SauvBusard:demo@example.test?secret=JBSWY3DPEHPK3PXP&issuer=SauvBusard" size={140} label="Code QR d’activation de la double authentification" />
      <QrCode value="https://example.test/a" size={80} label="Code QR du lien court" />
    </div>
  </section>

  <section class="card">
    <h2>Skeleton</h2>
    <div class="grid">
      <Skeleton variant="line" />
      <Skeleton variant="line" width="40%" />
      <Skeleton variant="rows" rows={4} />
      <Skeleton variant="block" height="80px" />
    </div>
  </section>

  <section class="card">
    <h2>EmptyState</h2>
    <div class="grid">
      <EmptyState inset title="Aucune observation" text="Aucune observation ne correspond aux filtres choisis." />
      <EmptyState title="Aucun nid" text="Créez une première fiche de nid pour commencer." align="center">
        {#snippet action()}<Button variant="primary" size="sm">Nouveau nid</Button>{/snippet}
      </EmptyState>
    </div>
  </section>

  <section class="card">
    <h2>ErrorState</h2>
    <div class="grid">
      <ErrorState message="Le serveur ne répond pas." code="HTTP 503" onretry={() => {}} />
      <ErrorState title="Accès refusé" message="Votre rôle ne permet pas de consulter cette page." align="center" />
    </div>
  </section>

  <section class="card wide">
    <h2>Banner</h2>
    <div class="banners">
      <Banner tone="info">Une nouvelle version des données est disponible.</Banner>
      <Banner tone="warning">
        Import partiel : 3 lignes ignorées.
        {#snippet action()}<Button size="sm">Voir le détail</Button>{/snippet}
      </Banner>
      <Banner tone="error">La synchronisation a échoué.</Banner>
      <Banner tone="offline">Vous êtes hors ligne : les données affichées peuvent être anciennes.</Banner>
      {#if banners[0]}<Banner tone="info" ondismiss={() => (banners[0] = false)}>Bannière que l’on peut fermer.</Banner>{/if}
      {#if banners[1]}
        <Banner tone="warning" ondismiss={() => (banners[1] = false)}>
          Un message d’avertissement nettement plus long, qui occupe plusieurs lignes lorsque la largeur disponible devient insuffisante pour l’afficher en une seule.
          {#snippet action()}<Button size="sm">Action</Button>{/snippet}
        </Banner>
      {/if}
    </div>
  </section>

  <section class="card wide">
    <h2>Tabs</h2>
    <Tabs
      label="Exemple"
      bind:value={tab}
      tabs={[
        { value: 'a', label: 'Observations', count: 1204 },
        { value: 'b', label: 'Nids', count: 212 },
        { value: 'c', label: 'Comptes' },
      ]}
    >
      {#snippet panel(current)}<p class="note">Contenu de l’onglet « {current} ».</p>{/snippet}
    </Tabs>
  </section>
</div>

<style>
  .sections {
    display: grid;
    grid-template-columns: repeat(auto-fit, minmax(380px, 1fr));
    gap: var(--space-4);
    align-items: start;
  }
  .card {
    min-width: 0;
    padding: var(--space-4);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    background: var(--surface);
  }
  .wide {
    grid-column: 1 / -1;
  }
  h2 {
    margin: 0 0 var(--space-3);
    font: var(--title-sm);
  }
  .grid.charts {
    grid-template-columns: repeat(auto-fill, minmax(420px, 1fr));
  }
  .grid.radios {
    grid-template-columns: repeat(auto-fill, minmax(380px, 1fr));
  }
  .grid {
    display: grid;
    grid-template-columns: repeat(auto-fill, minmax(170px, 1fr));
    gap: var(--space-3);
    align-items: start;
  }
  .row {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    gap: var(--space-3);
  }
  .stack {
    display: grid;
    gap: var(--space-2);
    justify-items: start;
  }
  .banners {
    display: grid;
    gap: var(--space-2);
  }
  .note {
    margin: 0;
    color: var(--text-muted);
  }
</style>
