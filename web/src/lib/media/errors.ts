import { ApiError } from '../api';
import { MediaEncodeError } from './plan';

const MESSAGES: Record<string, string> = {
  media_unsupported_format: 'Format non pris en charge : utilisez une photo JPEG ou une vidéo MP4.',
  media_dimensions_exceeded: 'Définition hors limites.',
  media_dimensions_too_small: 'Image trop petite : 64 px au moins sur le petit côté.',
  media_orientation_not_applied: 'L’orientation de la photo n’a pas été appliquée.',
  media_thumbnail_mismatch: 'La vignette ne correspond pas à l’image.',
  media_too_large: 'Fichier trop lourd, même après compression.',
  media_limit_reached: 'Nombre maximal de médias atteint pour cet élément.',
  media_decode_failed: 'Ce fichier ne peut pas être lu comme une image. Essayez une photo JPEG ou PNG.',
  media_empty: 'Le fichier est vide : choisissez une autre image.',
  media_not_image: 'Ce fichier n’est pas une image (PDF, document…) : choisissez une photo ou une capture d’écran.',
  media_encode_failed: 'Le fichier n’a pas pu être préparé.',
  video_codec_unsupported: 'Codec vidéo non accepté : H.264 8 bits attendu.',
  video_extra_tracks: 'La vidéo ne doit contenir ni son ni autre piste.',
  video_too_long: 'Vidéo trop longue : 30 secondes au plus.',
  video_too_short: 'Vidéo trop courte : 1 seconde au moins.',
  video_frame_rate_exceeded: 'Plus de 30 images par seconde.',
  video_bitrate_exceeded: 'Débit trop élevé : 4 Mbit/s au plus.',
  video_quota_exceeded: 'Quota de vidéos dépassé : supprimez d’anciennes vidéos.',
  photo_quota_exceeded: 'Quota de photos atteint : supprimez d’anciennes photos (la corbeille compte aussi) puis réessayez.',
  storage_full: 'Le stockage des médias du serveur est plein.',
  upload_checksum_mismatch: 'L’envoi a été corrompu : recommencez.',
  upload_offset_mismatch: 'Reprise de l’envoi impossible : recommencez.',
  payload_too_large: 'Fichier trop lourd.',
  forbidden: 'Vous ne pouvez pas ajouter de média ici.',
  not_found: 'L’élément n’existe plus.',
  network: 'Connexion impossible au serveur.',
  rate_limited: 'Trop de requêtes : patientez une minute.',
};

export const HEIC_MESSAGE = 'Format HEIC non pris en charge par ce navigateur : exportez la photo en JPEG.';
export const VIDEO_UNSUPPORTED_MESSAGE = 'Ajout de vidéo disponible dans l’app mobile ou sur un navigateur récent.';
export const COMPRESSION_REDUCED_MESSAGE = 'Compression réduite sur ce navigateur.';

export function mediaErrorMessage(error: unknown): string {
  if (error instanceof MediaEncodeError) {
    if (error.code === 'media_unsupported_format' && /^(heic|avif):/.test(error.message)) return HEIC_MESSAGE;
    return MESSAGES[error.code] ?? MESSAGES.media_encode_failed!;
  }
  if (error instanceof ApiError) return MESSAGES[error.code] ?? error.problem?.detail ?? 'Envoi refusé par le serveur.';
  if (error instanceof DOMException && error.name === 'AbortError') return 'Opération annulée.';
  if (error instanceof Error && MESSAGES[error.message]) return MESSAGES[error.message]!;
  return 'Une erreur est survenue.';
}
