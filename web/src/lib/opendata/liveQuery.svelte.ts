import { queryObjects, readableError } from './duckdb';
import type { Cell } from '../export/csv';

export interface Live<T> {
  rows: T[];
  loading: boolean;
  error: string;
  ready: boolean;
  retry: () => void;
}

export function liveQuery<T extends Record<string, Cell>>(sqlFn: () => string | null, delay = 150): Live<T> {
  const state = $state<Live<T>>({ rows: [], loading: true, error: '', ready: false, retry: () => (attempt.n += 1) });
  const attempt = $state({ n: 0 });
  let id = 0;
  $effect(() => {
    void attempt.n;
    const sql = sqlFn();
    const mine = ++id;
    if (sql === null) {
      state.rows = [];
      state.loading = false;
      return;
    }
    state.loading = true;
    const run = () =>
      queryObjects<T>(sql)
        .then((rows) => {
          if (mine !== id) return;
          state.rows = rows;
          state.error = '';
          state.loading = false;
          state.ready = true;
        })
        .catch((e: unknown) => {
          if (mine !== id) return;
          state.error = readableError(e);
          state.loading = false;
        });
    if (!state.ready) {
      void run();
      return;
    }
    const timer = setTimeout(run, delay);
    return () => clearTimeout(timer);
  });
  return state;
}
