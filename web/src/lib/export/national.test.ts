import { describe, expect, it } from 'vitest';
import { ApiError } from '../session/problem';
import type { Me } from '../session/types';
import {
  NATIONAL_EXPORT_EMPTY,
  NATIONAL_MFA,
  NATIONAL_RESERVED,
  NATIONAL_TEMPLATE_MISSING,
  canExportNationalXlsx,
  nationalExportBlockedReason,
  nationalExportMessage,
  nationalExportQuery,
  nationalFileName,
  templateFileError,
  templateUploadMessage,
} from './national';

const me = (patch: Partial<Me>): Me => ({ role: 'observer', status: 'active', mfa_session: false, ...patch }) as Me;

describe('canExportNationalXlsx', () => {
  it('allows data managers and admins in a 2FA session only', () => {
    expect(canExportNationalXlsx(me({ role: 'data_manager' }))).toBe(true);
    expect(canExportNationalXlsx(me({ role: 'admin', mfa_session: true }))).toBe(true);
    expect(canExportNationalXlsx(me({ role: 'admin', mfa_session: false }))).toBe(false);
    expect(canExportNationalXlsx(me({ role: 'observer' }))).toBe(false);
    expect(canExportNationalXlsx(me({ role: 'data_manager', status: 'pending' }))).toBe(false);
    expect(canExportNationalXlsx(null)).toBe(false);
  });

  it('explains why the export is hidden', () => {
    expect(nationalExportBlockedReason(me({ role: 'observer' }))).toBe(NATIONAL_RESERVED);
    expect(nationalExportBlockedReason(me({ role: 'admin' }))).toBe(NATIONAL_MFA);
    expect(nationalExportBlockedReason(me({ role: 'data_manager' }))).toBeNull();
  });
});

describe('national export request', () => {
  it('sends the sector only for the sector scope', () => {
    expect(nationalExportQuery(2026, 'all', 'abc')).toEqual({ season: 2026, scope: 'all' });
    expect(nationalExportQuery(2026, 'sector', 'abc')).toEqual({ season: 2026, scope: 'sector', sector_id: 'abc' });
  });

  it('takes the server file name, else derives it from the content type', () => {
    expect(nationalFileName('attachment; filename="nids_2026.zip"', 'application/zip', 2026)).toBe('nids_2026.zip');
    expect(nationalFileName(null, 'application/zip', 2025)).toBe('nids_2025.zip');
    expect(nationalFileName(null, 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet', 2025)).toBe('nids_2025.xlsx');
  });

  it('maps the error codes of the contract', () => {
    expect(nationalExportMessage(409, 'national_template_missing')).toBe(NATIONAL_TEMPLATE_MISSING);
    expect(nationalExportMessage(404, 'national_export_empty')).toBe(NATIONAL_EXPORT_EMPTY);
    expect(nationalExportMessage(403, 'national_export_forbidden')).toBe(NATIONAL_RESERVED);
    expect(nationalExportMessage(403, 'mfa_enrolment_required')).toBe(NATIONAL_MFA);
    expect(nationalExportMessage(404, 'not_found')).toBe('Ce secteur n’existe plus.');
    expect(nationalExportMessage(0, 'network')).toBe('Export impossible : connexion perdue.');
  });
});

describe('template upload', () => {
  it('checks extension and size before sending', () => {
    expect(templateFileError(new File(['x'], 'modele.xlsx'))).toBeNull();
    expect(templateFileError(new File(['x'], 'modele.xls'))).toBe('Choisissez un fichier Excel .xlsx.');
    const big = new File(['x'], 'modele.xlsx');
    Object.defineProperty(big, 'size', { value: 20 * 1024 * 1024 + 1 });
    expect(templateFileError(big)).toBe('Fichier trop lourd : 20 Mo au plus.');
  });

  it('shows the missing sheets named by the server', () => {
    const invalid = new ApiError(422, { type: 'about:blank', title: 'x', status: 422, code: 'national_template_invalid', detail: 'Feuilles manquantes : fiche_nid_N30' });
    expect(templateUploadMessage(invalid)).toBe('Ce fichier n’est pas le classeur national attendu. Feuilles manquantes : fiche_nid_N30');
    expect(templateUploadMessage(new ApiError(413, null))).toBe('Fichier trop lourd : 20 Mo au plus.');
    expect(templateUploadMessage(new ApiError(507, { type: 'about:blank', title: 'x', status: 507, code: 'storage_full' }))).toBe(
      'Le stockage du serveur est plein : libérez de la place avant d’importer.',
    );
  });
});
