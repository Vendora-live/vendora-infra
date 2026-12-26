// Run: node --test deploy/aws/web/viewer-request.test.js
const test = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');

// CloudFront Functions have no exports: load the file as CloudFront does.
const source = fs.readFileSync(path.join(__dirname, 'viewer-request.js'), 'utf8');
const handler = new Function(source + '; return handler;')();
const call = (uri, host = 'vendora.live', querystring = {}) =>
  handler({ request: { uri, querystring, headers: { host: { value: host } } } });

test('app routes get index.html', () => {
  for (const uri of ['/', '/products/1', '/individual/orders', '/auth/', '/track/TR123'])
    assert.equal(call(uri).uri, '/index.html', uri);
});

test('files are left alone, so a missing file is not answered with the page', () => {
  for (const uri of ['/main-ABC.js', '/robots.txt', '/assets/i18n/tr.json', '/favicon.png'])
    assert.equal(call(uri).uri, uri);
});

test('a dot in an earlier part of the path does not make it a file', () => {
  assert.equal(call('/stores/a.b/items').uri, '/index.html');
});

test('www goes to the bare domain with path and query', () => {
  const r = call('/verify', 'www.vendora.live', {
    token: { value: 'a%2Bb' },
    tag: { value: 'x', multiValue: [{ value: 'x' }, { value: 'y' }] },
    empty: { value: '' },
  });
  assert.equal(r.statusCode, 301);
  assert.equal(r.headers.location.value, 'https://vendora.live/verify?token=a%2Bb&tag=x&tag=y&empty=');
  assert.equal(call('/', 'www.vendora.live').headers.location.value, 'https://vendora.live/');
});
