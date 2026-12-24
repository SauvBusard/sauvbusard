<script lang="ts">
  import { GRADE_DESCRIPTION } from '../../lib/session/grade-texts';
  import { GRADES, GRADE_LABEL } from '../../lib/session/grades';
  import type { Role } from '../../lib/session/types';
  import Select from '../../lib/ui/Select.svelte';

  let {
    value = $bindable('observer'),
    label = 'Grade',
    hideLabel = false,
    describe = true,
    disabled = false,
    testid,
  }: { value?: Role; label?: string; hideLabel?: boolean; describe?: boolean; disabled?: boolean; testid: string } = $props();
</script>

<Select
  {label}
  {hideLabel}
  {disabled}
  bind:value={() => value, (v) => (value = v as Role)}
  options={GRADES.map((r) => ({ value: r, label: GRADE_LABEL[r] }))}
  help={describe ? GRADE_DESCRIPTION[value] : undefined}
  title={GRADE_DESCRIPTION[value]}
  {testid}
/>
