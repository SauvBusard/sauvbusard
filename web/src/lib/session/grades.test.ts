import { describe, expect, it } from 'vitest';
import { GRADE_DESCRIPTION, GRADE_REQUIRED_TITLE } from './grade-texts';
import { GRADES, GRADE_LABEL, gradeAtLeast, gradeLabel, gradeRank, isGrade } from './grades';

describe('grades', () => {
  it('orders the four grades from observer to admin', () => {
    expect(GRADES).toEqual(['observer', 'confirmed_observer', 'data_manager', 'admin']);
    expect(GRADES.map(gradeRank)).toEqual([0, 1, 2, 3]);
    expect(gradeRank(null)).toBe(-1);
  });

  it('includes every lower grade in a higher one', () => {
    for (const a of GRADES) for (const b of GRADES) expect(gradeAtLeast(a, b)).toBe(GRADES.indexOf(a) >= GRADES.indexOf(b));
    expect(gradeAtLeast({ role: 'data_manager' }, 'confirmed_observer')).toBe(true);
    expect(gradeAtLeast({ role: 'confirmed_observer' }, 'data_manager')).toBe(false);
    expect(gradeAtLeast(null, 'observer')).toBe(false);
    expect(gradeAtLeast(undefined, 'observer')).toBe(false);
  });

  it('labels and describes each grade in French', () => {
    expect(GRADES.map((g) => GRADE_LABEL[g])).toEqual(['Observateur', 'Observateur confirmé', 'Manageur de données', 'Administrateur']);
    for (const g of GRADES) {
      expect(GRADE_DESCRIPTION[g].length).toBeGreaterThan(20);
      expect(GRADE_REQUIRED_TITLE[g]).toMatch(/^Réservé aux /);
    }
    expect(GRADE_REQUIRED_TITLE.data_manager).toBe('Réservé aux manageurs de données');
  });

  it('recognises grades and keeps unknown values readable', () => {
    expect(isGrade('data_manager')).toBe(true);
    expect(isGrade('coordinator')).toBe(false);
    expect(isGrade(3)).toBe(false);
    expect(gradeLabel('confirmed_observer')).toBe('Observateur confirmé');
    expect(gradeLabel('coordinator')).toBe('coordinator');
  });
});
