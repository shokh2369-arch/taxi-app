{{flutter_js}}
{{flutter_build_config}}

// Set engine assetBase from <base href> so Image.asset URLs resolve (fixes 404 on web).
(function () {
  var b = document.querySelector('base');
  var h = b ? b.getAttribute('href') : null;
  if (h != null && h.indexOf('FLUTTER_BASE_HREF') !== -1) {
    h = '/';
    b.setAttribute('href', h);
  }
  if (!h || h.length === 0) h = '/';
  var assetBase = h.endsWith('/') ? h : h + '/';

  _flutter.loader.load({
    serviceWorkerSettings: {
      serviceWorkerVersion: {{flutter_service_worker_version}},
    },
    config: {
      assetBase: assetBase,
    },
  });
})();
