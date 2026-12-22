import { HIDDEN_AUTHOR, authorLabel, nestPermissions, nestView, type NestPermissions } from '../../lib/table/access';
import type { NestRecord } from './types';

export { HIDDEN_AUTHOR, nestPermissions, nestView, type NestPermissions };

export function nestAuthor(nest: Pick<NestRecord, 'author_hidden' | 'author_pseudonym' | 'author_id'>): string {
  return authorLabel(nest);
}

