(() => {
  'use strict';

  document.addEventListener('todo-count', (event) => {
    const raw = event.detail?.data;
    let payload = raw;
    if (typeof raw === 'string') {
      try {
        payload = JSON.parse(raw);
      } catch (_) {
        return;
      }
    }
    const count = payload?.count;
    const badge = document.getElementById('todo-count');
    if (badge && Number.isInteger(count)) badge.textContent = String(count);
  });
})();
