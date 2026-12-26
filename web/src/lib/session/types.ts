export type Role = 'observer' | 'confirmed_observer' | 'data_manager' | 'admin';

export type AccountStatus = 'pending' | 'active' | 'rejected' | 'suspended';

export type MembershipCardState = 'not_required' | 'missing' | 'submitted' | 'verified' | 'requested';
export type MembershipCardReason = 'unreadable' | 'invalid' | 'expired';

export interface MembershipCard {
  state: MembershipCardState;
  submitted_at: string | null;
  resubmit_reason: MembershipCardReason | null;
  requested_at: string | null;
  verified_at: string | null;
}

export interface Me {
  id: string;
  pseudonym: string;
  display_name: string | null;
  first_name?: string | null;
  last_name?: string | null;
  email?: string | null;
  role: Role;
  status: AccountStatus;
  status_reason: string | null;
  locale: 'fr' | 'en';
  created_at: string;
  coordinator_sector_ids: string[];
  accepted_privacy_policy_version: string | null;
  consent_required: boolean;
  totp_enabled: boolean;
  mfa_session: boolean;
  recovery_codes_remaining: number;
  deletion_due_at: string | null;
  pending_approvals: number | null;
  open_reports: number | null;
  accepted_terms_version: string | null;
  terms_required: boolean;
  membership_card: MembershipCard;
  national_volunteer_id?: string | null;
  video_bytes_used?: number;
  photo_bytes_used?: number;
  staff?: boolean;
  home_commune?: HomeCommune | null;
}

export interface HomeCommune {
  insee: string;
  name: string;
  lat: number;
  lon: number;
}

export interface TokenPair {
  access_token: string;
  refresh_token: string | null;
  token_type: 'Bearer';
  expires_in: number;
  user: Me;
}

export interface MfaChallenge {
  mfa_required: true;
  mfa_token: string;
  expires_in: number;
}

export interface RegisterRequest {
  pseudonym: string;
  password: string;
  display_name?: string | null;
  first_name: string;
  last_name: string;
  email: string;
  registration_note?: string | null;
  accepted_privacy_policy_version: string;
  accepted_terms_version: string;
}

export interface ResubmitRequest {
  first_name: string;
  last_name: string;
  email: string;
  pseudonym?: string;
  display_name: string | null;
  registration_note: string | null;
}

export interface RecoverRequest {
  login: string;
  code: string;
  new_password: string;
}

export interface Problem {
  type: string;
  title: string;
  status: number;
  code: string;
  required_grade?: Role;
  detail?: string;
  errors?: { field: string; message: string }[];
  server_record?: Record<string, unknown>;
  updated_at?: string;
  updated_by_pseudonym?: string | null;
}

export type Gate = 'deletion' | 'consent' | 'terms' | 'pending' | 'rejected' | null;
