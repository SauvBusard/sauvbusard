const VERSION = '__VERSION__';
const CACHE = 'sauvbusard-' + VERSION;
const FILES = __FILES__;
const SCOPE = new URL(self.registration.scope);
const INDEX = new URL('index.html', SCOPE).href;

self.addEventListener('install', (event) => {
  event.waitUntil(
    caches.open(CACHE).then((cache) =>
      Promise.all(
        FILES.map((file) =>
          fetch(new Request(new URL(file, SCOPE).href, { cache: 'reload' })).then((response) => {
            if (!response.ok) throw new Error(file + ' ' + response.status);
            return cache.put(new URL(file, SCOPE).href, response);
          }),
        ),
      ),
    ),
  );
});

self.addEventListener('activate', (event) => {
  event.waitUntil(
    caches
      .keys()
      .then((keys) =>
        Promise.all(keys.filter((key) => key.startsWith('sauvbusard-') && key !== CACHE).map((key) => caches.delete(key))),
      ),
  );
});

self.addEventListener('fetch', (event) => {
  const request = event.request;
  const url = new URL(request.url);
  if (request.method !== 'GET' || url.origin !== SCOPE.origin || !url.pathname.startsWith(SCOPE.pathname)) return;
  const target = request.mode === 'navigate' ? INDEX : request.url;
  event.respondWith(
    caches.open(CACHE).then((cache) =>
      cache.match(target, { ignoreSearch: true }).then((hit) => hit || fetch(request)),
    ),
  );
});
