<script lang="ts">
  import Button from '../../../lib/ui/Button.svelte';
  import Dialog from '../../../lib/ui/Dialog.svelte';
  import TextArea from '../../../lib/ui/TextArea.svelte';
  import { TID } from '../testids';

  let { open = $bindable(false), onimport }: { open?: boolean; onimport: (text: string) => void } = $props();

  let text = $state('');

  $effect(() => {
    if (open) text = '';
  });

  function submit() {
    if (!text.trim()) return;
    onimport(text);
    open = false;
  }
</script>

<Dialog bind:open title="Coller depuis un tableur" description="Copiez une plage de cellules (avec ou sans ligne d’en-têtes) puis collez-la ici." width={640} testid={TID.series.pasteDialog}>
  <TextArea label="Cellules copiées" bind:value={text} rows={10} spellcheck={false} data-autofocus testid={TID.series.paste} help="Colonnes séparées par des tabulations ; les fichiers CSV à point-virgule sont aussi acceptés." />
  {#snippet footer()}
    <Button variant="secondary" onclick={() => (open = false)}>Annuler</Button>
    <Button variant="primary" disabled={!text.trim()} onclick={submit} testid={TID.series.pasteApply}>Importer</Button>
  {/snippet}
</Dialog>
