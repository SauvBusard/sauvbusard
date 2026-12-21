import { mutate, type BatchOperation, type BatchResult } from '../data';
import { chunk } from './bulk';

export async function runBatch(operations: BatchOperation[]): Promise<BatchResult[]> {
  const results: BatchResult[] = [];
  for (const part of chunk(operations)) results.push(...(await mutate(part)));
  return results;
}
