import { queryObjects } from './duckdb';
import type { Cell } from '../export/csv';

export function liveQuery<T extends Record<string, Cell>>(sqlFn: () => string | null) {
  const state = $state({ rows: [] as T[], loading: true, error: '' });
  let id = 0;
  $effect(() => {
    const sql = sqlFn();
    const mine = ++id;
    if (sql === null) {
      state.rows = [];
      state.loading = false;
      return;
    }
    state.loading = true;
    queryObjects<T>(sql)
      .then((rows) => {
        if (mine !== id) return;
        state.rows = rows;
        state.error = '';
        state.loading = false;
      })
      .catch((e: unknown) => {
        if (mine !== id) return;
        state.error = e instanceof Error ? e.message : String(e);
        state.loading = false;
      });
  });
  return state;
}
