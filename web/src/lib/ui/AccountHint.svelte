<script lang="ts">
  let { value, testid }: { value: string; testid?: string } = $props();
</script>

<input class="sr-only" type="text" name="username" autocomplete="username" {value} tabindex="-1" aria-hidden="true" data-testid={testid} />
