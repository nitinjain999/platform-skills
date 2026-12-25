'use strict';
const test = require('node:test');
const assert = require('node:assert');
const { handler } = require('../lambda-edge/functions/viewer-request.js');

const req = (uri, { method = 'GET', headers = {} } = {}) => ({
  Records: [{ cf: { request: { uri, method, headers } } }],
});
const cookie = (value) => ({ cookie: [{ key: 'Cookie', value }] });

test('viewer-request', async (t) => {
  t.mock.method(Math, 'random', () => 0.9); // bucket "a" when no cookie decides

  assert.strictEqual((await handler(req('/health'))).uri, '/health');
  assert.strictEqual((await handler(req('/health'))).headers['x-ab-bucket'], undefined);
  assert.strictEqual((await handler(req('/health/../api/admin'))).status, '400');
  assert.strictEqual((await handler(req('/x/%2E%2e/api/admin'))).status, '400');
  assert.strictEqual((await handler(req('/api/admin'))).status, '401');
  assert.strictEqual((await handler(req('/api/admin', { method: 'POST' }))).status, '405');
  const authed = { authorization: [{ key: 'Authorization', value: 'Bearer abc' }] };
  assert.strictEqual((await handler(req('/api/admin', { headers: authed }))).uri, '/api/admin');

  assert.strictEqual((await handler(req('/page', { headers: cookie('ab=b') }))).uri, '/v2/page');
  assert.strictEqual((await handler(req('/page', { headers: cookie('theme=dark; ab=b; lang=en') }))).uri, '/v2/page');
  assert.strictEqual((await handler(req('/page', { headers: cookie('ab=a') }))).uri, '/page');
  const returning = await handler(req('/page', { headers: cookie('ab=b') }));
  assert.strictEqual(returning.headers['x-ab-bucket'], undefined);

  // "tab" only ends in "ab": it is not the A/B cookie.
  const other = await handler(req('/page', { headers: cookie('tab=b') }));
  assert.strictEqual(other.uri, '/page');
  assert.strictEqual(other.headers['x-ab-bucket'][0].value, 'a');

  const split = { cookie: [{ key: 'Cookie', value: 'x=1' }, { key: 'Cookie', value: 'ab=b' }] };
  assert.strictEqual((await handler(req('/page', { headers: split }))).uri, '/v2/page');
  const invalid = await handler(req('/page', { headers: cookie('ab=c') }));
  assert.strictEqual(invalid.uri, '/page');
  assert.strictEqual(invalid.headers['x-ab-bucket'][0].value, 'a');

  Math.random.mock.mockImplementation(() => 0.1); // bucket "b"
  const fresh = await handler(req('/healthz'));
  assert.strictEqual(fresh.uri, '/v2/healthz'); // not a bypass path
  assert.strictEqual(fresh.headers['x-ab-bucket'][0].value, 'b');
});

// The file has no exports (CloudFront Functions runtime), so load it as text.
const fs = require('node:fs');
const path = require('node:path');
const rewrite = new Function(
  fs.readFileSync(path.join(__dirname, '../functions/url-rewrite.js'), 'utf8') + '; return handler;'
)();
const cf = (uri) => rewrite({ request: { uri } });

test('url-rewrite', () => {
  const product = cf('/product/123');
  assert.strictEqual(product.uri, '/product');
  assert.deepStrictEqual(product.querystring, { id: { value: '123' } });
  assert.strictEqual(cf('/public/../private/').statusCode, 400);
  assert.strictEqual(cf('/%2e%2e/secret/').statusCode, 400);
  assert.strictEqual(cf('/a/.%2E/b').statusCode, 400);
  assert.strictEqual(cf('/x/../y.txt').statusCode, 400);
  assert.strictEqual(cf('/about/').uri, '/about/index.html');
  assert.strictEqual(cf('/dashboard/settings').uri, '/index.html');
  assert.strictEqual(cf('/assets/app.js').uri, '/assets/app.js');
});
