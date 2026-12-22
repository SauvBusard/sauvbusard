<script lang="ts">
  import AccountLayout from './AccountLayout.svelte';
  import MfaCard from './MfaCard.svelte';
  import PasswordCard from './PasswordCard.svelte';
  import SessionsCard from './SessionsCard.svelte';
  import SecurityEvents from './SecurityEvents.svelte';
  import TokensCard from './TokensCard.svelte';
</script>

<AccountLayout title="Sécurité" lead="Mot de passe, double authentification, sessions actives et historique des actions sur votre compte.">
  <PasswordCard />
  <MfaCard />
  <SessionsCard />
  <TokensCard />
  <SecurityEvents />
</AccountLayout>
