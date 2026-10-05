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

  // The add form targets the list, not itself, so nothing clears its input unless the page does.
  document.addEventListener('htmx:finally:request', (event) => {
    const form = event.target;
    if (!(form instanceof HTMLFormElement) || !form.hasAttribute('data-reset-on-success')) return;
    const ctx = event.detail?.ctx;
    if (ctx?.status === 'swapped' && ctx.response?.raw?.ok) form.reset();
  });
})();
