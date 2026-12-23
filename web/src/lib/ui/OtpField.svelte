<script lang="ts">
  import TextField from './TextField.svelte';
  import { OTP_LENGTH, otpDigits } from './autofill';

  let {
    label,
    value = $bindable(''),
    input = $bindable(),
    autosubmit = false,
    help,
    error,
    testid,
    ...rest
  }: {
    label: string;
    value?: string;
    input?: HTMLInputElement;
    autosubmit?: boolean;
    help?: string;
    error?: string | null;
    testid?: string;
    [key: `data-${string}`]: unknown;
  } = $props();

  function accept(raw: string) {
    const next = otpDigits(raw);
    const completed = next.length === OTP_LENGTH && value.length !== OTP_LENGTH;
    value = next;
    if (input && input.value !== next) input.value = next;
    if (autosubmit && completed) input?.form?.requestSubmit();
  }
</script>

<TextField
  {label}
  {help}
  {error}
  {testid}
  bind:input
  bind:value={() => value, accept}
  name="totp"
  autocomplete="one-time-code"
  inputmode="numeric"
  pattern="[0-9]*"
  maxlength={OTP_LENGTH}
  spellcheck="false"
  mono
  required
  onpaste={(e: ClipboardEvent) => {
    e.preventDefault();
    accept(e.clipboardData?.getData('text') ?? '');
  }}
  {...rest}
/>
