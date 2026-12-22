import { mutate, type BatchOperation, type BatchResult, type MutateOptions } from '../data';

export function runBatch(operations: BatchOperation[], options?: MutateOptions): Promise<BatchResult[]> {
  return mutate(operations, options);
}
