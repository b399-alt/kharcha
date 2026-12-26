const PHOTO_PATTERN = /^data:image\/(jpeg|png|webp);base64,([A-Za-z0-9+/]+={0,2})$/;

function validPhoto(photoBase64) {
  if (photoBase64 == null) return true;
  if (typeof photoBase64 !== 'string' || photoBase64.length > 1_500_000) {
    return false;
  }

  const match = PHOTO_PATTERN.exec(photoBase64);
  if (!match) return false;
  const [, mime, encoded] = match;
  const bytes = Buffer.from(encoded, 'base64');
  if (
    bytes.length === 0 ||
    bytes.toString('base64').replace(/=+$/, '') !== encoded.replace(/=+$/, '')
  ) {
    return false;
  }

  if (mime === 'jpeg') {
    return bytes.length >= 3 &&
      bytes[0] === 0xff && bytes[1] === 0xd8 && bytes[2] === 0xff;
  }
  if (mime === 'png') {
    return bytes.length >= 8 &&
      bytes.subarray(0, 8).equals(Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]));
  }
  return bytes.length >= 12 &&
    bytes.toString('ascii', 0, 4) === 'RIFF' &&
    bytes.toString('ascii', 8, 12) === 'WEBP';
}

module.exports = { validPhoto };
