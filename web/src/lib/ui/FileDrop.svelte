<script lang="ts">
  import UploadIcon from '@lucide/svelte/icons/upload';
  import Button from './Button.svelte';
  import Field from './Field.svelte';

  let {
    label,
    accept,
    multiple = false,
    required = false,
    help,
    error,
    hideLabel = false,
    testid,
    disabled = false,
    prompt = 'Déposez vos fichiers ici ou',
    onfiles,
  }: {
    label: string;
    accept?: string;
    multiple?: boolean;
    required?: boolean;
    help?: string;
    error?: string | null;
    hideLabel?: boolean;
    testid?: string;
    disabled?: boolean;
    prompt?: string;
    onfiles?: (files: File[]) => void;
  } = $props();

  const id = $props.id();
  let input = $state<HTMLInputElement>();
  let over = $state(false);

  function emit(list: FileList | null) {
    const files = list ? Array.from(list) : [];
    if (files.length) onfiles?.(multiple ? files : files.slice(0, 1));
  }

  function ondrop(event: DragEvent) {
    event.preventDefault();
    over = false;
    if (!disabled) emit(event.dataTransfer?.files ?? null);
  }

  function ondragover(event: DragEvent) {
    event.preventDefault();
    if (!disabled) over = true;
  }
</script>

<Field {id} {label} {required} {help} {error} {hideLabel} {testid}>
  {#snippet children({ describedby, invalid })}
    <div
      class={['zone', { over, invalid, disabled }]}
      role="group"
      aria-label={label}
      aria-describedby={describedby}
      data-testid={testid}
      {ondrop}
      {ondragover}
      ondragleave={() => (over = false)}
    >
      <UploadIcon size={16} strokeWidth={1.75} aria-hidden="true" />
      <span class="prompt">{prompt}</span>
      <Button size="sm" {disabled} onclick={() => input?.click()} testid={testid ? `${testid}.choose` : undefined}>Choisir des fichiers</Button>
      <input
        {id}
        bind:this={input}
        type="file"
        hidden
        {accept}
        {multiple}
        {disabled}
        onchange={(e) => {
          emit(e.currentTarget.files);
          e.currentTarget.value = '';
        }}
      />
    </div>
  {/snippet}
</Field>

<style>
  .zone {
    display: flex;
    flex-wrap: wrap;
    align-items: center;
    justify-content: center;
    gap: var(--space-2);
    padding: var(--space-4);
    border: 1px dashed var(--control-border);
    border-radius: var(--radius-card);
    background: var(--surface);
    color: var(--text-muted);
    font: var(--text-md);
    transition:
      background-color var(--dur-fast) var(--ease),
      border-color var(--dur-fast) var(--ease);
  }
  .zone.over {
    border-style: solid;
    border-color: var(--primary);
    background: var(--surface-selected);
    color: var(--text);
  }
  .zone.invalid {
    border-color: var(--danger);
  }
  .zone.disabled {
    background: var(--surface-muted);
    border-color: var(--border);
    color: var(--text-disabled);
  }
</style>
