import { observationView, stripSensitiveObservation, type ObservationView } from '../../lib/table/access';

export { observationView, type ObservationView };

export function project<T extends Record<string, unknown>>(record: T): T {
  return stripSensitiveObservation(record);
}
