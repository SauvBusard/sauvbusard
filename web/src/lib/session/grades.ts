import type { Role } from './types';

export const GRADES: Role[] = ['observer', 'confirmed_observer', 'data_manager', 'admin'];

export const GRADE_LABEL: Record<Role, string> = {
  observer: 'Observateur',
  confirmed_observer: 'Observateur confirmé',
  data_manager: 'Manageur de données',
  admin: 'Administrateur',
};

export function isGrade(value: unknown): value is Role {
  return typeof value === 'string' && (GRADES as string[]).includes(value);
}

export function gradeRank(role: Role | null | undefined): number {
  return role ? GRADES.indexOf(role) : -1;
}

export function gradeAtLeast(subject: { role: Role } | Role | null | undefined, grade: Role): boolean {
  const role = typeof subject === 'string' ? subject : subject?.role;
  return gradeRank(role) >= gradeRank(grade);
}

export function gradeLabel(role: string): string {
  return isGrade(role) ? GRADE_LABEL[role] : role;
}

export const GRADE_REFUSED_SENTENCE = "Votre grade (Observateur) donne accès à l'application mobile. Demandez à un administrateur l'accès au site.";
