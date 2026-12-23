import { routes as account } from '../features/account/routes';
import { routes as admin } from '../features/admin/routes';
import { routes as analysis } from '../features/analysis/routes';
import { routes as auth } from '../features/auth/routes';
import { routes as data } from '../features/data/routes';
import { routes as entry } from '../features/entry/routes';
import { routes as glossary } from '../features/glossary/routes';
import { routes as fielddays } from '../features/fielddays/routes';
import { routes as media } from '../features/media/routes';
import { routes as moderation } from '../features/moderation/routes';
import { routes as nests } from '../features/nests/routes';
import { routes as observations } from '../features/observations/routes';
import { routes as publicRoutes } from '../features/public/routes';
import { routes as sql } from '../features/sql/routes';
import { routes as trash } from '../features/trash/routes';
import { routes as users } from '../features/users/routes';
import { routes as workspace } from '../features/workspace/routes';
import { routes as dev } from './dev/routes';
import type { RouteDef } from './types';

export const ROUTES: RouteDef[] = [
  ...publicRoutes,
  ...auth,
  ...workspace,
  ...observations,
  ...nests,
  ...entry,
  ...fielddays,
  ...media,
  ...users,
  ...analysis,
  ...sql,
  ...data,
  ...admin,
  ...moderation,
  ...account,
  ...glossary,
  ...trash,
  ...dev,
];
