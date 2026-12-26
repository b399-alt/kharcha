const { brotliCompress } = require('node:zlib');

const MIN_COMPRESS_BYTES = 1024;

function brotliJson(req, res, next) {
  const originalEnd = res.end;

  res.end = function end(chunk, encoding, callback) {
    const contentType = String(res.getHeader('Content-Type') ?? '');
    const supportsBrotli = req.acceptsEncodings('br') === 'br';
    const body = Buffer.isBuffer(chunk)
      ? chunk
      : typeof chunk === 'string'
        ? Buffer.from(chunk, typeof encoding === 'string' ? encoding : 'utf8')
        : null;

    if (
      res.headersSent ||
      req.method === 'HEAD' ||
      res.statusCode === 204 ||
      res.statusCode === 304 ||
      !supportsBrotli ||
      !contentType.includes('application/json') ||
      !body ||
      body.length < MIN_COMPRESS_BYTES
    ) {
      return originalEnd.call(this, chunk, encoding, callback);
    }

    res.vary('Accept-Encoding');
    const done = typeof encoding === 'function' ? encoding : callback;
    return brotliCompress(body, (error, compressed) => {
      if (error) {
        req.log?.warn({ errorType: error.name }, 'Brotli compression failed.');
        return originalEnd.call(res, chunk, done);
      }

      res.removeHeader('Content-Length');
      res.removeHeader('ETag');
      res.setHeader('Content-Encoding', 'br');
      return originalEnd.call(res, compressed, done);
    });
  };

  next();
}

module.exports = brotliJson;
