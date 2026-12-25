'use strict';

/**
 * Lambda@Edge viewer-request handler.
 *
 * Runs at every edge location before the cache is checked.
 * Use cases: lightweight auth, geo-based redirect, A/B routing by cookie.
 *
 * Constraints:
 * - Network calls are possible but strongly discouraged — they add latency at every edge location
 * - No environment variables — embed config as constants or use CloudFront KeyValueStore
 * - Max 128 MB memory, 5s timeout
 * - No body access at viewer-request (use origin-request for body)
 */

const BYPASS_PATHS = ['/health', '/favicon.ico'];
const ALLOWED_METHODS = ['GET', 'HEAD', 'OPTIONS'];

exports.handler = async (event) => {
  const request = event.Records[0].cf.request;
  const headers = request.headers;
  const uri = request.uri;
  const method = request.method;

  // Refuse dot segments, plain or percent-encoded, before any path rule reads the URI
  if (uri.toLowerCase().replace(/%2e/g, '.').includes('..')) {
    return {
      status: '400',
      statusDescription: 'Bad Request',
      headers: {
        'cache-control': [{ key: 'Cache-Control', value: 'no-store' }],
      },
    };
  }

  // Pass through health checks and static assets without auth (exact match only)
  if (BYPASS_PATHS.includes(uri)) {
    return request;
  }

  // Example: enforce GET/HEAD/OPTIONS only on /api/ paths
  if (uri.startsWith('/api/') && !ALLOWED_METHODS.includes(method)) {
    return {
      status: '405',
      statusDescription: 'Method Not Allowed',
      headers: {
        allow: [{ key: 'Allow', value: ALLOWED_METHODS.join(', ') }],
        'cache-control': [{ key: 'Cache-Control', value: 'no-store' }],
      },
    };
  }

  // Example: require Authorization header on /api/ (validate signature inline — no network)
  if (uri.startsWith('/api/')) {
    const authHeader = headers['authorization'];
    if (!authHeader || !authHeader[0].value.startsWith('Bearer ')) {
      return {
        status: '401',
        statusDescription: 'Unauthorized',
        headers: {
          'www-authenticate': [{ key: 'WWW-Authenticate', value: 'Bearer realm="api"' }],
          'cache-control': [{ key: 'Cache-Control', value: 'no-store' }],
        },
      };
    }
    // Validate the JWT signature here using the crypto module (available in Lambda@Edge)
    // Never make network calls to a token endpoint — validate locally using a cached public key
  }

  // Example: A/B routing by cookie — send 20% of traffic to /v2/ origin path
  const cookies = (headers['cookie'] || []).map((h) => h.value).join(';');
  let bucket = cookies.match(/(?:^|;)\s*ab=([ab])\s*(?:;|$)/)?.[1];

  if (!bucket) {
    bucket = Math.random() < 0.2 ? 'b' : 'a';
    // Attach a request header so the origin or a viewer-response function can set Set-Cookie.
    // Do NOT set Set-Cookie on the *request* — it is sent to the origin, not the viewer,
    // so the browser never receives it and the user gets re-bucketed on every uncached request.
    request.headers['x-ab-bucket'] = [{ key: 'X-Ab-Bucket', value: bucket }];
  }

  if (bucket === 'b') {
    request.uri = '/v2' + uri;
  }

  return request;
};
