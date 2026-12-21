<script lang="ts">
  import { prefs, setDensity, setMotion, setShortcuts, setTheme, type Density, type MotionPref, type ThemePref } from '../../app/prefs.svelte';
  import RadioGroup from '../../lib/ui/RadioGroup.svelte';
  import Switch from '../../lib/ui/Switch.svelte';
  import AccountLayout from './AccountLayout.svelte';
  import Section from './Section.svelte';
  import { TID } from './testids';
</script>

<AccountLayout title="Préférences" lead="Réglages de cet ordinateur : ils s’appliquent tout de suite et restent dans ce navigateur.">
  <Section title="Affichage">
    <RadioGroup
      label="Thème"
      bind:value={() => prefs.theme, (v) => setTheme(v as ThemePref)}
      options={[
        { value: 'system', label: 'Système' },
        { value: 'light', label: 'Clair' },
        { value: 'dark', label: 'Sombre' },
      ]}
      testid={TID.prefs.theme}
    />
    <RadioGroup
      label="Densité des tableaux"
      bind:value={() => prefs.density, (v) => setDensity(v as Density)}
      options={[
        { value: 'compact', label: 'Compacte' },
        { value: 'standard', label: 'Standard' },
        { value: 'comfortable', label: 'Confortable' },
      ]}
      help="Compacte : 28 px par ligne. Standard : 32 px. Confortable : 40 px."
      testid={TID.prefs.density}
    />
    <RadioGroup
      label="Mouvement"
      bind:value={() => prefs.motion, (v) => setMotion(v as MotionPref)}
      options={[
        { value: 'system', label: 'Suivre le système' },
        { value: 'reduce', label: 'Réduit' },
        { value: 'full', label: 'Complet' },
      ]}
      help="Réduit : aucune animation de panneau ni de boîte de dialogue."
      testid={TID.prefs.motion}
    />
  </Section>

  <Section title="Clavier">
    <Switch
      bind:checked={() => prefs.shortcuts, (v) => setShortcuts(v)}
      label="Raccourcis à une touche"
      help="Par exemple g puis o pour aller aux observations. Désactivez-les si vous utilisez un lecteur d’écran ou une dictée vocale. Les raccourcis avec Ctrl restent actifs."
      testid={TID.prefs.shortcuts}
    />
  </Section>
</AccountLayout>
