import type { MediaEncodeErrorCode, PhotoOptions } from './plan';

export type EncoderName = 'jpegli' | 'canvas';

export interface InitMessage {
  type: 'init';
  wasmUrl: string;
  forceFallback: boolean;
}

export interface PhotoRequest {
  type: 'photo';
  id: number;
  file: Blob;
  options: PhotoOptions;
}

export interface PixelsRequest {
  type: 'pixels';
  id: number;
  pixels: ArrayBuffer;
  width: number;
  height: number;
  channels: 3 | 4;
  quality: number;
  progressive: boolean;
}

export type WorkerRequest = InitMessage | PhotoRequest | PixelsRequest;

export interface EncodedImage {
  bytes: Uint8Array;
  width: number;
  height: number;
  quality: number;
}

export interface EncodedPhoto {
  full: EncodedImage;
  thumb: EncodedImage;
  encoder: EncoderName;
}

export type WorkerResponse =
  | { type: 'photo'; id: number; photo: EncodedPhoto }
  | { type: 'pixels'; id: number; bytes: Uint8Array; encoder: EncoderName }
  | { type: 'error'; id: number; code: MediaEncodeErrorCode; message: string };
