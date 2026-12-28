<script lang="ts">
  import BirdIcon from '@lucide/svelte/icons/bird';
  import CalendarCheckIcon from '@lucide/svelte/icons/calendar-check';
  import EggIcon from '@lucide/svelte/icons/egg';
  import ImageIcon from '@lucide/svelte/icons/image';
  import UserIcon from '@lucide/svelte/icons/user';
  import VideoIcon from '@lucide/svelte/icons/video';
  import type { Component } from 'svelte';
  import type { TrashType } from './trash';

  let { type }: { type: TrashType | 'user' } = $props();

  const ICONS: Record<TrashType | 'user', Component> = {
    observation: BirdIcon,
    nest: EggIcon,
    nest_visit: EggIcon,
    nest_chick: EggIcon,
    photo: ImageIcon,
    video: VideoIcon,
    field_day: CalendarCheckIcon,
    user: UserIcon,
  };

  const Icon = $derived(ICONS[type]);
</script>

<Icon size={16} aria-hidden="true" />
