// CloudFront Function (cloudfront-js-2.0) of https://vendora.live, runs on every request.
//   www.vendora.live -> 301 to the bare domain
//   app routes (last part has no dot) -> index.html, Angular does the rest
//   files -> unchanged, so a missing file stays an error instead of becoming the page
function handler(event) {
  var request = event.request;
  var host = request.headers.host.value;

  if (host.startsWith('www.')) {
    var pairs = [];
    for (var name in request.querystring) {
      var param = request.querystring[name];
      (param.multiValue || [param]).forEach(function (p) {
        pairs.push(name + '=' + p.value);
      });
    }
    var query = pairs.length ? '?' + pairs.join('&') : '';
    return {
      statusCode: 301,
      statusDescription: 'Moved Permanently',
      headers: { location: { value: 'https://' + host.slice(4) + request.uri + query } },
    };
  }

  if (!request.uri.split('/').pop().includes('.')) request.uri = '/index.html';
  return request;
}
