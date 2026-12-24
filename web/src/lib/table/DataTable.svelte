<script lang="ts" generics="R">
  import { tick, type Snippet } from 'svelte';
  import ArrowDownIcon from '@lucide/svelte/icons/arrow-down';
  import ArrowUpIcon from '@lucide/svelte/icons/arrow-up';
  import EmptyState from '../ui/EmptyState.svelte';
  import ErrorState from '../ui/ErrorState.svelte';
  import Skeleton from '../ui/Skeleton.svelte';
  import { formatInt } from '../ui/format';
  import { isTypingTarget } from '../ui/keys';
  import ColumnMenu from './ColumnMenu.svelte';
  import DensityMenu from './DensityMenu.svelte';
  import { fitColumns, orderedColumns, rangeIds } from './model';
  import { GRID } from './testids';
  import HelpTip from '../glossary/LazyHelpTip.svelte';
  import { DENSITY_METRICS, type CellCommit, type CellEditor, type ColumnDef, type Density, type OpenRequest, type SortKey } from './types';
  import { cycleSort } from './urlstate.svelte';
  import { scrollTopToReveal, windowFor } from './virtual';

  let {
    rows,
    columns,
    visible,
    rowId,
    total = null,
    sort = [],
    onsort,
    selectable = false,
    selected = [],
    onselect,
    activeId = $bindable(null),
    onopen,
    onhover,
    hoverId = null,
    oncommit,
    onresize,
    widths = {},
    density,
    loading = false,
    error = null,
    onretry,
    hasMore = false,
    onloadmore,
    cell,
    empty,
    footer,
    label,
    testids = {},
    height = 'fill',
    rowLabel,
    rowDisabled,
    toolbar = true,
    toolbarEnd,
    hideCount = false,
    noun = ['ligne', 'lignes'],
    defaultVisible = [],
    onvisible,
    ondensity,
  }: {
    rows: R[];
    columns: ColumnDef<R>[];
    visible: string[];
    rowId: (r: R) => string;
    total?: number | null;
    sort?: SortKey[];
    onsort?: (next: SortKey[]) => void;
    selectable?: boolean;
    selected?: string[];
    onselect?: (ids: string[]) => void;
    activeId?: string | null;
    onopen?: (req: OpenRequest) => void;
    onhover?: (id: string | null) => void;
    hoverId?: string | null;
    oncommit?: (c: CellCommit<R>) => Promise<void>;
    onresize?: (key: string, width: number) => void;
    widths?: Record<string, number>;
    density: Density;
    loading?: boolean;
    error?: string | null;
    onretry?: () => void;
    hasMore?: boolean;
    onloadmore?: () => void;
    cell?: Snippet<[R, ColumnDef<R>]>;
    empty?: Snippet;
    footer?: Snippet<[{ template: string }]>;
    label: string;
    testids?: Partial<{
      root: string;
      rowcount: string;
      header: (key: string) => string;
      row: (id: string, index: number) => string;
      cell: (id: string, index: number, key: string) => string;
      check: (id: string) => string;
      selectAll: string;
    }>;
    height?: 'fill' | number;
    rowLabel?: (r: R) => string;
    rowDisabled?: (r: R) => boolean;
    toolbar?: boolean;
    toolbarEnd?: Snippet;
    hideCount?: boolean;
    noun?: [string, string];
    defaultVisible?: string[];
    onvisible?: (next: string[]) => void;
    ondensity?: (next: Density) => void;
  } = $props();

  const gridId = $props.id();
  const metrics = $derived(DENSITY_METRICS[density]);
  const checkWidth = 36;
  const colWidth = (c: ColumnDef<R>) => Math.max(c.minWidth ?? 48, widths[c.key] ?? c.width);
  const wanted = $derived(orderedColumns(columns, visible));
  let boxWidth = $state(0);
  let showAll = $state(false);
  const autoHidden = $derived(!showAll && boxWidth > 0 ? fitColumns(wanted, colWidth, boxWidth - 2, selectable ? checkWidth : 0) : []);
  const cols = $derived(wanted.filter((c) => !autoHidden.includes(c.key)));
  const template = $derived([...(selectable ? [`${checkWidth}px`] : []), ...cols.map((c) => `${colWidth(c)}px`)].join(' '));
  const minWidth = $derived((selectable ? checkWidth : 0) + cols.reduce((n, c) => n + colWidth(c), 0));
  const count = $derived(total ?? rows.length);
  const selectedSet = $derived(new Set(selected));
  const indexById = $derived(new Map(rows.map((r, i) => [rowId(r), i])));

  let scroller = $state<HTMLElement>();
  let scrollTop = $state(0);
  let viewport = $state(600);
  let anchor = $state<string | null>(null);
  let editing = $state<{ id: string; key: string; raw: string; error: string | null } | null>(null);
  let pending = $state<{ id: string; key: string } | null>(null);
  let cellError = $state<{ id: string; key: string; message: string } | null>(null);
  let errorTimer: ReturnType<typeof setTimeout> | null = null;
  let announce = $state('');

  const win = $derived(windowFor(rows.length, metrics.row, scrollTop, viewport - metrics.header));
  const shown = $derived(rows.slice(win.start, win.end));
  const tabId = $derived(activeId && indexById.has(activeId) ? activeId : rows[0] ? rowId(rows[0]) : null);
  const allChecked = $derived(rows.length > 0 && rows.every((r) => selectedSet.has(rowId(r))));
  const someChecked = $derived(!allChecked && rows.some((r) => selectedSet.has(rowId(r))));
  const nounText = $derived(count === 1 ? noun[0] : noun[1]);
  const countText = $derived(`${formatInt(count)} ${nounText}`);

  $effect(() => {
    announce = countText;
  });

  $effect(() => {
    if (hasMore && !loading && rows.length > 0 && win.end >= rows.length - 30) onloadmore?.();
  });

  function sortOf(key: string): SortKey | undefined {
    return sort.find((s) => s.key === key);
  }

  const isEditing = (id: string, c: ColumnDef<R>) => editing?.id === id && editing.key === c.key;
  const isFailed = (id: string, c: ColumnDef<R>) => cellError?.id === id && cellError.key === c.key;
  const isEditable = (row: R, c: ColumnDef<R>) => !!c.editor && !!oncommit && c.editor.canEdit(row);

  function sortAria(key: string): 'ascending' | 'descending' | 'none' {
    const s = sortOf(key);
    return s ? (s.desc ? 'descending' : 'ascending') : 'none';
  }

  function onheader(e: MouseEvent, c: ColumnDef<R>) {
    onsort?.(cycleSort(sort, c.key, e.shiftKey));
  }

  function setActive(id: string | null) {
    activeId = id;
  }

  async function reveal(id: string, focus: boolean) {
    const i = indexById.get(id);
    if (i === undefined || !scroller) return;
    scroller.scrollTop = scrollTopToReveal(i, metrics.row, scroller.scrollTop, scroller.clientHeight, metrics.header);
    scrollTop = scroller.scrollTop;
    await tick();
    if (focus) scroller.querySelector<HTMLElement>(`[data-row-id="${CSS.escape(id)}"]`)?.focus({ preventScroll: true });
  }

  export function scrollToId(id: string): void {
    void reveal(id, false);
  }

  export function focusRow(id: string): void {
    setActive(id);
    void reveal(id, true);
  }

  function move(delta: number, extend: boolean) {
    if (!rows.length) return;
    const current = activeId !== null ? (indexById.get(activeId) ?? -1) : -1;
    const next = Math.min(rows.length - 1, Math.max(0, current < 0 ? (delta > 0 ? 0 : rows.length - 1) : current + delta));
    const id = rowId(rows[next]!);
    if (extend && selectable) {
      const from = anchor ?? (activeId ?? id);
      anchor = from;
      onselect?.(rangeIds(rows.map(rowId), from, id));
    }
    focusRow(id);
  }

  function toggleCheck(id: string) {
    if (!selectable) return;
    anchor = id;
    onselect?.(selectedSet.has(id) ? selected.filter((s) => s !== id) : [...selected, id]);
  }

  function rowClick(e: MouseEvent, row: R) {
    if ((e.target as HTMLElement).closest('[data-check], [data-editor]')) return;
    const id = rowId(row);
    if (selectable && e.shiftKey && anchor) {
      onselect?.(rangeIds(rows.map(rowId), anchor, id));
      setActive(id);
      return;
    }
    if (selectable && (e.ctrlKey || e.metaKey)) {
      toggleCheck(id);
      setActive(id);
      return;
    }
    setActive(id);
    const cell = (e.target as HTMLElement).closest<HTMLElement>('[data-col]');
    const col = cell ? cols.find((c) => c.key === cell.dataset.col) : undefined;
    if (oncommit && col?.editor?.canEdit(row)) {
      if (e.detail > 1) return;
      clearTimeout(openTimer);
      openTimer = setTimeout(() => onopen?.({ id, full: false }), 240);
      return;
    }
    onopen?.({ id, full: false });
  }

  let openTimer: ReturnType<typeof setTimeout> | undefined;

  function keydown(e: KeyboardEvent) {
    if (editing) return;
    if (isTypingTarget(e.target)) return;
    const target = e.target as HTMLElement;
    const inCheckbox = target.closest('[data-check]');
    const inControl = !inCheckbox && target.closest('button, a[href], [role="button"], [role="menuitem"], select') !== null;
    const current = activeId ?? (target.closest<HTMLElement>('[data-row-id]')?.dataset.rowId ?? null);
    const mod = e.ctrlKey || e.metaKey;
    const key = e.key;
    if (mod && !e.altKey && key.toLowerCase() === 'a' && selectable) {
      e.preventDefault();
      onselect?.(rows.map(rowId));
      return;
    }
    if (mod || e.altKey) return;
    switch (key) {
      case 'j':
      case 'ArrowDown':
        e.preventDefault();
        move(1, e.shiftKey && key === 'ArrowDown');
        break;
      case 'k':
      case 'ArrowUp':
        e.preventDefault();
        move(-1, e.shiftKey && key === 'ArrowUp');
        break;
      case 'PageDown':
        e.preventDefault();
        move(Math.max(1, Math.floor(viewport / metrics.row) - 1), false);
        break;
      case 'PageUp':
        e.preventDefault();
        move(-Math.max(1, Math.floor(viewport / metrics.row) - 1), false);
        break;
      case 'Home':
        e.preventDefault();
        move(-rows.length, false);
        break;
      case 'End':
        e.preventDefault();
        move(rows.length, false);
        break;
      case 'Enter':
        if (current && !inCheckbox && !inControl) {
          e.preventDefault();
          activeId = current;
          onopen?.({ id: current, full: e.shiftKey });
        }
        break;
      case 'x':
      case ' ':
        if (current && !(key === ' ' && (inCheckbox || inControl))) {
          e.preventDefault();
          activeId = current;
          toggleCheck(current);
        }
        break;
      case 'F2':
        if (activeId) {
          const row = rows[indexById.get(activeId) ?? -1];
          const col = row && cols.find((c) => c.editor?.canEdit(row));
          if (row && col) {
            e.preventDefault();
            startEdit(row, col);
          }
        }
        break;
    }
  }

  function initialOf(row: R, c: ColumnDef<R>): string {
    return c.editor?.initial ? c.editor.initial(row) : String(c.value(row) ?? '');
  }

  function startEdit(row: R, c: ColumnDef<R>) {
    if (!c.editor || !c.editor.canEdit(row) || !oncommit) return;
    clearTimeout(openTimer);
    cellError = null;
    editing = { id: rowId(row), key: c.key, raw: initialOf(row, c), error: null };
    setActive(rowId(row));
    void tick().then(() => scroller?.querySelector<HTMLElement>('[data-editor]')?.focus());
  }

  function validate(raw: string, row: R, c: ColumnDef<R>): string | null {
    const ed = c.editor!;
    const value = raw.trim();
    if (ed.kind === 'integer') {
      if (value === '') return ed.nullable ? null : 'Valeur obligatoire';
      if (!/^-?\d+$/.test(value)) return 'Entier attendu';
      const n = Number(value);
      if (ed.min !== undefined && n < ed.min) return `Minimum ${ed.min}`;
      if (ed.max !== undefined && n > ed.max) return `Maximum ${ed.max}`;
    } else if (ed.kind === 'text') {
      if (ed.maxLength !== undefined && value.length > ed.maxLength) return `${ed.maxLength} caractères au plus`;
      if (value === '' && !ed.nullable) return 'Valeur obligatoire';
    } else if (ed.kind === 'select' || ed.kind === 'date') {
      if (value === '' && !ed.nullable) return 'Valeur obligatoire';
    }
    return ed.validate ? ed.validate(raw, row) : null;
  }

  function cancelEdit() {
    const id = editing?.id;
    editing = null;
    if (id) void tick().then(() => focusRow(id));
  }

  async function commitEdit(moveTo: 'none' | 'next' | 'prev' = 'none'): Promise<void> {
    const state = editing;
    if (!state || !oncommit) return;
    const row = rows[indexById.get(state.id) ?? -1];
    const c = cols.find((x) => x.key === state.key);
    if (!row || !c) {
      editing = null;
      return;
    }
    const message = validate(state.raw, row, c);
    if (message) {
      editing = { ...state, error: message };
      return;
    }
    const changed = state.raw !== initialOf(row, c);
    editing = null;
    if (moveTo !== 'none') {
      const target = nextEditable(row, c, moveTo === 'next' ? 1 : -1);
      if (target) startEdit(target.row, target.col);
    } else void tick().then(() => focusRow(state.id));
    if (!changed) return;
    pending = { id: state.id, key: state.key };
    try {
      await oncommit({ row, column: c, raw: state.raw });
    } catch (e) {
      cellError = { id: state.id, key: state.key, message: e instanceof Error ? e.message : 'Modification refusée' };
      if (errorTimer) clearTimeout(errorTimer);
      errorTimer = setTimeout(() => (cellError = null), 6000);
    } finally {
      pending = null;
    }
  }

  function nextEditable(row: R, c: ColumnDef<R>, dir: 1 | -1): { row: R; col: ColumnDef<R> } | null {
    let ri = indexById.get(rowId(row)) ?? 0;
    let ci = cols.findIndex((x) => x.key === c.key) + dir;
    for (;;) {
      while (ci >= 0 && ci < cols.length) {
        const r = rows[ri]!;
        const col = cols[ci]!;
        if (col.editor?.canEdit(r)) return { row: r, col };
        ci += dir;
      }
      ri += dir;
      if (ri < 0 || ri >= rows.length) return null;
      ci = dir === 1 ? 0 : cols.length - 1;
    }
  }

  function editorKey(e: KeyboardEvent) {
    e.stopPropagation();
    if (e.key === 'Enter') {
      e.preventDefault();
      void commitEdit();
    } else if (e.key === 'Escape') {
      e.preventDefault();
      cancelEdit();
    } else if (e.key === 'Tab') {
      e.preventDefault();
      void commitEdit(e.shiftKey ? 'prev' : 'next');
    }
  }

  function editorBlur(e: FocusEvent) {
    if (e.relatedTarget instanceof HTMLElement && e.relatedTarget.closest('[data-editor]')) return;
    if (editing) void commitEdit();
  }

  let resizing: { key: string; startX: number; startW: number } | null = null;

  function startResize(e: PointerEvent, c: ColumnDef<R>) {
    e.preventDefault();
    e.stopPropagation();
    resizing = { key: c.key, startX: e.clientX, startW: colWidth(c) };
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
  }
  function moveResize(e: PointerEvent) {
    if (!resizing) return;
    onresize?.(resizing.key, Math.max(48, resizing.startW + e.clientX - resizing.startX));
  }
  function endResize() {
    resizing = null;
  }

  function autoFit(c: ColumnDef<R>) {
    const ctx = document.createElement('canvas').getContext('2d');
    if (!ctx) return;
    ctx.font = `${metrics.font}px ${getComputedStyle(document.body).fontFamily}`;
    let w = ctx.measureText(c.label).width + 40;
    for (const r of shown) w = Math.max(w, ctx.measureText(c.text(r)).width + metrics.pad * 2 + (c.rich ? 28 : 0));
    onresize?.(c.key, Math.min(400, Math.max(48, Math.ceil(w))));
  }

  function onscroll() {
    if (scroller) scrollTop = scroller.scrollTop;
  }

  $effect(() => {
    if (!scroller) return;
    const ro = new ResizeObserver(() => {
      viewport = scroller!.clientHeight;
      boxWidth = scroller!.clientWidth;
    });
    ro.observe(scroller);
    viewport = scroller.clientHeight;
    boxWidth = scroller.clientWidth;
    return () => ro.disconnect();
  });

  function cellTestid(id: string, i: number, key: string): string {
    return testids.cell ? testids.cell(id, i, key) : GRID.cell(id, key);
  }
</script>

<div class={['table', { fill: height === 'fill' }]} style:height={height === 'fill' ? undefined : `${height}px`} style:--row-h="{metrics.row}px" style:--head-h="{metrics.header}px" style:--fs="{metrics.font}px" style:--pad="{metrics.pad}px">
  <div class="sr-only" aria-live="polite" role="status">{announce}</div>
  {#if error && rows.length === 0}
    <div class="state" data-testid={GRID.error}><ErrorState message={error} {onretry} /></div>
  {:else}
    {#if loading && rows.length > 0}<div class="progress" aria-hidden="true"></div>{/if}
    <!-- svelte-ignore a11y_no_noninteractive_element_interactions -->
    <div class="scroller" bind:this={scroller} {onscroll} onkeydown={keydown} onpointerleave={() => onhover?.(null)} role="presentation">
      <div
        class="grid"
        id={gridId}
        role="grid"
        aria-label={label}
        aria-rowcount={count + 1}
        aria-colcount={cols.length + (selectable ? 1 : 0)}
        aria-multiselectable={selectable || undefined}
        style:min-width="{minWidth}px"
        data-testid={testids.root ?? GRID.root}
      >
        <div class="row head" role="row" aria-rowindex={1} style:grid-template-columns={template}>
          {#if selectable}
            <div class="cell check sticky" role="columnheader">
              <input
                type="checkbox"
                data-check
                aria-label="Tout sélectionner"
                checked={allChecked}
                indeterminate={someChecked}
                onchange={() => onselect?.(allChecked ? [] : rows.map(rowId))}
                data-testid={testids.selectAll ?? GRID.selectAll}
              />
            </div>
          {/if}
          {#each cols as c, ci (c.key)}
            <div class={['cell', 'hcell', { end: c.align === 'end', sorted: !!sortOf(c.key), first: ci === 0, withcheck: selectable }]} role="columnheader" aria-sort={sortAria(c.key)} data-testid={testids.header ? testids.header(c.key) : GRID.header(c.key)}>
              <button type="button" class="hbtn" onclick={(e) => onheader(e, c)} aria-label={`Trier par ${c.label}${c.unit ? ` (${c.unit})` : ''}`}>
                <span class="hlabel">{c.label}{#if c.unit}<span class="unit"> ({c.unit})</span>{/if}</span>
                {#if sortOf(c.key)}
                  {#if sortOf(c.key)?.desc}<ArrowDownIcon size={12} aria-hidden="true" />{:else}<ArrowUpIcon size={12} aria-hidden="true" />{/if}
                  {#if sort.length > 1}<span class="rank" aria-hidden="true">{sort.findIndex((x) => x.key === c.key) + 1}</span>{/if}
                {/if}
              </button>
              {#if c.tip}<HelpTip field={c.tip} />{/if}
              <!-- svelte-ignore a11y_no_static_element_interactions -->
              <span
                class="grip"
                onpointerdown={(e) => startResize(e, c)}
                onpointermove={moveResize}
                onpointerup={endResize}
                ondblclick={() => autoFit(c)}
                data-testid={GRID.resize(c.key)}
              ></span>
            </div>
          {/each}
        </div>

        {#if rows.length === 0}
          {#if loading}
            <div class="state"><Skeleton variant="rows" rows={8} testid={GRID.loading} /></div>
          {:else}
            <div class="state" data-testid={GRID.empty}>
              {#if empty}{@render empty()}{:else}<EmptyState inset title="Aucune ligne" />{/if}
            </div>
          {/if}
        {:else}
          <div class="body" role="rowgroup" style:height="{win.total}px">
            <div class="window" style:transform="translateY({win.offset}px)">
              {#each shown as row, k (rowId(row))}
                {@render dataRow(row, rowId(row), win.start + k)}
              {/each}
            </div>
          </div>
        {/if}
        {#if footer}
          <div class="foot">{@render footer({ template })}</div>
        {/if}
      </div>
    </div>
  {/if}

  {#if toolbar}
    <div class="toolbar">
      {#if onvisible}<ColumnMenu {columns} {visible} {defaultVisible} {onvisible} {autoHidden} onshowall={() => (showAll = true)} />{/if}
      {#if autoHidden.length}
        <button type="button" class="hidden-cue" onclick={() => (showAll = true)} title="Afficher toutes les colonnes (défilement horizontal)" data-testid={GRID.hiddenCue}>
          {autoHidden.length} {autoHidden.length === 1 ? 'colonne masquée' : 'colonnes masquées'}
        </button>
      {:else if showAll && wanted.length && fitColumns(wanted, colWidth, boxWidth - 2, selectable ? checkWidth : 0).length}
        <button type="button" class="hidden-cue" onclick={() => (showAll = false)} data-testid={GRID.hiddenCue}>Masquer selon la largeur</button>
      {/if}
      {#if ondensity}<DensityMenu {density} {ondensity} />{/if}
      {@render toolbarEnd?.()}
      <span class={['count', { 'sr-only': hideCount }]} data-testid={testids.rowcount ?? GRID.rowcount}>{countText}</span>
    </div>
  {/if}
</div>

{#snippet dataRow(row: R, id: string, i: number)}
                <!-- svelte-ignore a11y_click_events_have_key_events -->
                <div
                  class={['row', 'data', { checked: selectedSet.has(id), active: activeId === id, hovered: hoverId === id, disabled: rowDisabled?.(row) }]}
                  role="row"
                  aria-rowindex={i + 2}
                  aria-selected={selectable ? selectedSet.has(id) : undefined}
                  aria-label={rowLabel?.(row)}
                  tabindex={tabId === id ? 0 : -1}
                  data-row-id={id}
                  data-active={activeId === id ? '' : undefined}
                  style:grid-template-columns={template}
                  onclick={(e) => rowClick(e, row)}
                  onpointerenter={() => onhover?.(id)}
                  data-testid={testids.row ? testids.row(id, i) : GRID.row(id)}
                >
                  {#if selectable}
                    <div class="cell check sticky" role="gridcell">
                      <input type="checkbox" data-check aria-label="Sélectionner la ligne" checked={selectedSet.has(id)} onchange={() => toggleCheck(id)} data-testid={testids.check ? testids.check(id) : GRID.check(id)} />
                    </div>
                  {/if}
                  {#each cols as c, ci (c.key)}
                    <!-- svelte-ignore a11y_no_static_element_interactions -->
                    <div
                      class={['cell', { first: ci === 0, withcheck: selectable, end: c.align === 'end', mono: c.mono, num: c.align === 'end', editing: isEditing(id, c), pending: pending?.id === id && pending.key === c.key, failed: isFailed(id, c) }]}
                      role="gridcell"
                      aria-invalid={isFailed(id, c) || undefined}
                      ondblclick={isEditable(row, c) ? () => startEdit(row, c) : undefined}
                      tabindex={isEditable(row, c) ? -1 : undefined}
                      data-col={c.key}
                      data-testid={cellTestid(id, i, c.key)}
                    >
                      {#if isEditing(id, c) && editing && c.editor}
                        {@render editor(row, c, c.editor, editing)}
                      {:else if c.rich && cell}
                        {@render cell(row, c)}
                      {:else}
                        <span class="txt" title={c.text(row)}>{c.text(row)}</span>
                      {/if}
                      {#if isFailed(id, c) && cellError}<span class="err" role="status" data-testid={GRID.editorError}>{cellError.message}</span>{/if}
                    </div>
                  {/each}
                </div>
{/snippet}

{#snippet editor(row: R, c: ColumnDef<R>, ed: CellEditor<R>, st: { id: string; key: string; raw: string; error: string | null })}
                        {#if ed.kind === 'select' || ed.kind === 'boolean'}
                          <select data-editor aria-label={c.label} bind:value={st.raw} onkeydown={editorKey} onblur={editorBlur} onchange={() => void commitEdit()} data-testid={GRID.editor}>
                            {#if ed.kind === 'boolean'}
                              <option value="true">Oui</option>
                              <option value="false">Non</option>
                            {:else}
                              {#if ed.nullable}<option value="">–</option>{/if}
                              {#each ed.options?.() ?? [] as o (o.value)}<option value={o.value}>{o.label}</option>{/each}
                            {/if}
                          </select>
                        {:else}
                          <input
                            data-editor
                            aria-label={c.label}
                            aria-invalid={st.error ? true : undefined}
                            type={ed.kind === 'date' ? 'date' : 'text'}
                            inputmode={ed.kind === 'integer' ? 'numeric' : undefined}
                            min={ed.min}
                            max={ed.max}
                            maxlength={ed.maxLength}
                            bind:value={st.raw}
                            oninput={() => (st.error = validate(st.raw, row, c))}
                            onkeydown={editorKey}
                            onblur={editorBlur}
                            onwheel={(e) => e.preventDefault()}
                            data-testid={GRID.editor}
                          />
  {/if}
  {#if st.error}<span class="err" role="alert" data-testid={GRID.editorError}>{st.error}</span>{/if}
{/snippet}

<style>
  .table {
    position: relative;
    display: flex;
    flex-direction: column;
    min-height: 0;
    background: var(--surface);
    border: 1px solid var(--border);
    border-radius: var(--radius-card);
    overflow: hidden;
  }
  .table.fill {
    flex: 1;
  }
  .scroller {
    flex: 1;
    min-height: 0;
    overflow: auto;
    position: relative;
  }
  .grid {
    font-size: var(--fs);
    line-height: 1.25;
  }
  .row {
    display: grid;
    align-items: stretch;
    min-width: 100%;
  }
  .head {
    position: sticky;
    top: 0;
    z-index: 3;
    height: var(--head-h);
    background: var(--surface-muted);
    border-bottom: 1px solid var(--border);
  }
  .body {
    position: relative;
  }
  .window {
    will-change: transform;
  }
  .data {
    height: var(--row-h);
    border-bottom: 1px solid var(--border);
    background: var(--surface);
    cursor: pointer;
    outline: none;
  }
  .data:hover,
  .data.hovered {
    background: var(--surface-muted);
  }
  .data.checked {
    background: var(--surface-selected);
  }
  .data:focus-visible,
  .data.active:focus-within {
    outline: 2px solid var(--focus);
    outline-offset: -2px;
  }
  .data.disabled {
    opacity: 0.6;
  }
  .cell {
    position: relative;
    display: flex;
    align-items: center;
    min-width: 0;
    padding: 0 var(--pad);
    overflow: hidden;
    white-space: nowrap;
  }
  .cell.end {
    justify-content: flex-end;
    text-align: right;
  }
  .cell.num {
    font-variant-numeric: tabular-nums;
  }
  .cell.mono {
    font-family: var(--font-mono);
    font-size: 0.93em;
  }

  .txt {
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .sticky {
    position: sticky;
    left: 0;
    z-index: 2;
    background: inherit;
    justify-content: center;
    padding: 0;
  }
  .head .sticky {
    background: var(--surface-muted);
  }
  .cell.first {
    position: sticky;
    left: 0;
    z-index: 1;
    background: inherit;
  }
  .cell.first.withcheck {
    left: 36px;
  }
  .head .cell.first {
    background: var(--surface-muted);
  }
  .check input {
    width: 16px;
    height: 16px;
    margin: 0;
    accent-color: var(--primary);
    cursor: pointer;
  }
  .hcell {
    padding: 0;
    color: var(--text-muted);
    font-weight: 500;
  }
  .hcell.sorted {
    color: var(--text);
  }
  .hbtn {
    display: flex;
    align-items: center;
    gap: var(--space-1);
    flex: 1;
    min-width: 0;
    height: 100%;
    padding: 0 var(--pad);
    border: 0;
    background: none;
    color: inherit;
    font: inherit;
    font-weight: inherit;
    cursor: pointer;
  }
  .hcell.end .hbtn {
    justify-content: flex-end;
  }
  .hbtn:hover {
    background: var(--hover);
  }
  .hbtn:focus-visible {
    outline: 2px solid var(--focus);
    outline-offset: -2px;
  }
  .hlabel {
    overflow: hidden;
    text-overflow: ellipsis;
  }
  .unit {
    font-weight: 400;
  }
  .rank {
    font-size: 10px;
    color: var(--text-muted);
  }
  .grip {
    position: absolute;
    top: 0;
    right: 0;
    width: 6px;
    height: 100%;
    cursor: col-resize;
    touch-action: none;
  }
  .grip:hover {
    background: var(--control-border);
    opacity: 0.4;
  }
  .cell.editing {
    overflow: visible;
    padding: 0 2px;
    z-index: 4;
  }
  .cell.editing input,
  .cell.editing select {
    width: 100%;
    height: calc(var(--row-h) - 6px);
    font: inherit;
    padding: 0 6px;
    border: 1px solid var(--focus);
    border-radius: var(--radius-control);
    background: var(--surface);
    color: var(--text);
  }
  .cell.editing input[aria-invalid='true'] {
    border-color: var(--danger);
  }
  .cell.pending {
    opacity: 0.6;
    font-style: normal;
    background: var(--hover);
  }
  .cell.failed {
    box-shadow: inset 0 0 0 1px var(--danger);
  }
  .err {
    position: absolute;
    left: 0;
    top: 100%;
    z-index: 5;
    padding: 2px var(--space-2);
    border-radius: var(--radius-control);
    background: var(--danger-surface);
    color: var(--danger);
    font: var(--text-xs);
    white-space: nowrap;
    box-shadow: var(--shadow-1);
  }
  .foot {
    position: sticky;
    bottom: 0;
    z-index: 3;
    background: var(--surface-muted);
    border-top: 1px solid var(--border);
  }
  .state {
    padding: var(--space-6);
  }
  .toolbar {
    display: flex;
    align-items: center;
    gap: var(--space-2);
    padding: var(--space-1) var(--space-2);
    border-top: 1px solid var(--border);
    background: var(--surface-muted);
    min-height: 36px;
  }
  .hidden-cue {
    border: 0;
    background: none;
    padding: 2px var(--space-2);
    border-radius: var(--radius-control);
    color: var(--text-muted);
    font: var(--text-sm);
    cursor: pointer;
  }
  .hidden-cue:hover {
    background: var(--hover);
    color: var(--text);
  }
  .count {
    margin-left: auto;
    color: var(--text-muted);
    font: var(--text-sm);
    font-variant-numeric: tabular-nums;
  }
  .progress {
    position: absolute;
    top: 0;
    left: 0;
    right: 0;
    height: 2px;
    z-index: 6;
    background: linear-gradient(90deg, transparent, var(--primary), transparent);
    background-size: 40% 100%;
    background-repeat: no-repeat;
    animation: slide 1.2s var(--ease, ease) infinite;
  }
  @keyframes slide {
    from {
      background-position: -40% 0;
    }
    to {
      background-position: 140% 0;
    }
  }
  @media (prefers-reduced-motion: reduce) {
    .progress {
      animation: none;
      background-position: 50% 0;
    }
  }
</style>
