<script lang="ts">
  import Button from '../../lib/ui/Button.svelte';
  import Dialog from '../../lib/ui/Dialog.svelte';
  import { MOD } from './testids';

  let { onfinish }: { onfinish: (confirmed: boolean) => void } = $props();

  let open = $state(true);
  let confirmed = false;
  let dialog = $state<ReturnType<typeof Dialog>>();

  function confirm() {
    confirmed = true;
    dialog?.close();
  }
</script>

<Dialog bind:this={dialog} bind:open title="Masquer cet utilisateur" width={440} testid={MOD.block.dialog} onclose={() => onfinish(confirmed)}>
  <p class="msg">Ses observations, ses nids et ses médias seront cachés pour vous seul. La personne n’en est jamais prévenue. Vous pourrez le démasquer depuis Compte, Utilisateurs masqués.</p>
  {#snippet footer()}
    <Button variant="secondary" onclick={() => dialog?.close()} testid={MOD.block.cancel} data-autofocus>Annuler</Button>
    <Button variant="primary" onclick={confirm} testid={MOD.block.confirm}>Masquer</Button>
  {/snippet}
</Dialog>

<style>
  .msg {
    max-width: 56ch;
  }
</style>
