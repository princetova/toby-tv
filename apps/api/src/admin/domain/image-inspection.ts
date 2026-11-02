import type { ArtworkMimeType } from './artwork-storage.port.js';

export interface InspectedImage {
  readonly mimeType: ArtworkMimeType;
  readonly width: number;
  readonly height: number;
}

export function inspectImage(bytes: Uint8Array): InspectedImage | null {
  return inspectPng(bytes) ?? inspectJpeg(bytes) ?? inspectWebp(bytes);
}

function inspectPng(bytes: Uint8Array): InspectedImage | null {
  const signature = [137, 80, 78, 71, 13, 10, 26, 10];
  if (bytes.length < 24 || !signature.every((value, i) => bytes[i] === value)) {
    return null;
  }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  const width = view.getUint32(16);
  const height = view.getUint32(20);
  return validDimensions(width, height)
    ? { mimeType: 'image/png', width, height }
    : null;
}

function inspectJpeg(bytes: Uint8Array): InspectedImage | null {
  if (bytes.length < 4 || bytes[0] !== 0xff || bytes[1] !== 0xd8) return null;
  let offset = 2;
  while (offset + 9 < bytes.length) {
    if (bytes[offset]! !== 0xff) {
      offset += 1;
      continue;
    }
    const marker = bytes[offset + 1]!;
    offset += 2;
    if (marker === 0xd8 || marker === 0xd9) continue;
    if (offset + 2 > bytes.length) return null;
    const length = (bytes[offset]! << 8) | bytes[offset + 1]!;
    if (length < 2 || offset + length > bytes.length) return null;
    if (
      (marker >= 0xc0 && marker <= 0xc3) ||
      (marker >= 0xc5 && marker <= 0xc7) ||
      (marker >= 0xc9 && marker <= 0xcb) ||
      (marker >= 0xcd && marker <= 0xcf)
    ) {
      const height = (bytes[offset + 3]! << 8) | bytes[offset + 4]!;
      const width = (bytes[offset + 5]! << 8) | bytes[offset + 6]!;
      return validDimensions(width, height)
        ? { mimeType: 'image/jpeg', width, height }
        : null;
    }
    offset += length;
  }
  return null;
}

function inspectWebp(bytes: Uint8Array): InspectedImage | null {
  if (
    bytes.length < 30 ||
    ascii(bytes, 0, 4) !== 'RIFF' ||
    ascii(bytes, 8, 4) !== 'WEBP'
  ) {
    return null;
  }
  const chunk = ascii(bytes, 12, 4);
  let width = 0;
  let height = 0;
  if (chunk === 'VP8X') {
    width = 1 + readUint24Le(bytes, 24);
    height = 1 + readUint24Le(bytes, 27);
  } else if (
    chunk === 'VP8 ' &&
    bytes[23] === 0x9d &&
    bytes[24] === 0x01 &&
    bytes[25] === 0x2a
  ) {
    width = ((bytes[27]! << 8) | bytes[26]!) & 0x3fff;
    height = ((bytes[29]! << 8) | bytes[28]!) & 0x3fff;
  } else if (chunk === 'VP8L' && bytes[20] === 0x2f) {
    const bits =
      bytes[21]! |
      (bytes[22]! << 8) |
      (bytes[23]! << 16) |
      (bytes[24]! << 24);
    width = (bits & 0x3fff) + 1;
    height = ((bits >>> 14) & 0x3fff) + 1;
  }
  return validDimensions(width, height)
    ? { mimeType: 'image/webp', width, height }
    : null;
}

function validDimensions(width: number, height: number): boolean {
  return width > 0 && height > 0 && width <= 32_768 && height <= 32_768;
}

function readUint24Le(bytes: Uint8Array, offset: number): number {
  return (
    bytes[offset]! |
    (bytes[offset + 1]! << 8) |
    (bytes[offset + 2]! << 16)
  );
}

function ascii(bytes: Uint8Array, offset: number, length: number): string {
  return String.fromCharCode(...bytes.slice(offset, offset + length));
}
