(function () {
  'use strict';

  const mutatingMethods = new Set(['POST', 'PUT', 'PATCH', 'DELETE']);
  const selfRequestIds = new Set();
  const maxLocalUpdateMs = 100;
  let uiSnapshot = null;
  let permanentSequence = 0;
  let preserveExtensionRegistered = false;

  function nextRequestId() {
    return globalThis.crypto?.randomUUID?.() ?? `tauriel-${Date.now()}-${Math.random().toString(16).slice(2)}`;
  }

  function rememberRequestId(requestId) {
    selfRequestIds.add(requestId);
    globalThis.setTimeout(() => selfRequestIds.delete(requestId), 60_000);
  }

  function csrfToken() {
    return document.querySelector('meta[name="csrf-token"]')?.content ?? '';
  }

  function configureHtmx() {
    if (!globalThis.htmx) return;
    globalThis.htmx.config.sse ??= {};
    globalThis.htmx.config.sse.pauseOnBackground = false;
    if (!preserveExtensionRegistered) {
      globalThis.htmx.registerExtension('tauriel-preserve', {
        htmx_before_morph_node: (oldNode) => {
          if (oldNode instanceof Element && oldNode.matches('[data-permanent]')) return false;
        },
      });
      preserveExtensionRegistered = true;
    }
  }

  function requestContext(event) {
    return event.detail?.ctx?.request ?? null;
  }

  function attachRequestHeaders(event) {
    const request = requestContext(event);
    if (!request) return;
    const requestId = nextRequestId();
    request.headers['X-Tauriel-Request-ID'] = requestId;
    rememberRequestId(requestId);
    if (mutatingMethods.has(String(request.method).toUpperCase())) {
      const token = csrfToken();
      if (token) request.headers['X-CSRF-Token'] = token;
    }
  }

  function permanentKey(element, generate = true) {
    if (element.id) return `id:${element.id}`;
    let key = element.dataset.taurielPermanentKey;
    if (!key && generate) {
      key = `generated-${++permanentSequence}`;
      element.dataset.taurielPermanentKey = key;
    }
    return key ? `key:${key}` : null;
  }

  function focusLocator(element) {
    if (!element) return null;
    if (element.id) return `#${CSS.escape(element.id)}`;
    if (element.name) return `[name="${CSS.escape(element.name)}"]`;
    return null;
  }

  function captureUiState() {
    const active = document.activeElement;
    return {
      scrollX: globalThis.scrollX,
      scrollY: globalThis.scrollY,
      focus: focusLocator(active),
      selectionStart: active?.selectionStart ?? null,
      selectionEnd: active?.selectionEnd ?? null,
      permanent: new Map(
        Array.from(document.querySelectorAll('[data-permanent]'), (element) => [permanentKey(element), element]),
      ),
      permanentOrder: Array.from(document.querySelectorAll('[data-permanent]')),
    };
  }

  function restoreUiState(snapshot) {
    if (!snapshot) return;
    const candidates = Array.from(document.querySelectorAll('[data-permanent]'));
    for (const [index, candidate] of candidates.entries()) {
      const key = permanentKey(candidate, false);
      const ordered = snapshot.permanentOrder[index];
      const preserved = (key && snapshot.permanent.get(key)) ||
        (!key && ordered?.tagName === candidate.tagName ? ordered : null);
      if (preserved && preserved !== candidate) candidate.replaceWith(preserved);
    }
    globalThis.scrollTo(snapshot.scrollX, snapshot.scrollY);
    const active = snapshot.focus ? document.querySelector(snapshot.focus) : null;
    if (active) {
      active.focus({ preventScroll: true });
      if (snapshot.selectionStart !== null && typeof active.setSelectionRange === 'function') {
        active.setSelectionRange(snapshot.selectionStart, snapshot.selectionEnd);
      }
    }
  }

  function fallbackMorph(target, html, snapshot) {
    const parsed = new DOMParser().parseFromString(html, 'text/html');
    let replacement;
    if (target === document.body) {
      replacement = parsed.body;
    } else {
      replacement = target.id ? parsed.getElementById(target.id) : null;
      replacement ??= parsed.body.firstElementChild;
      if (!replacement) {
        replacement = target.cloneNode(false);
        replacement.innerHTML = html;
      }
    }

    const candidates = [
      ...(replacement.matches?.('[data-permanent]') ? [replacement] : []),
      ...replacement.querySelectorAll('[data-permanent]'),
    ];
    const targetPermanentOrder = snapshot.permanentOrder.filter(
      (element) => element === target || target.contains(element),
    );
    for (const [index, candidate] of candidates.entries()) {
      const key = permanentKey(candidate, false);
      const ordered = targetPermanentOrder[index];
      const preserved = (key && snapshot.permanent.get(key)) ||
        (!key && ordered?.tagName === candidate.tagName ? ordered : null);
      if (!preserved || preserved === candidate) continue;
      candidate.replaceWith(preserved);
      if (candidate === replacement) replacement = preserved;
    }

    const liveTarget = target === document.body ? document.body : (target.id && document.getElementById(target.id)) || target;
    liveTarget.replaceWith(replacement);
    try {
      globalThis.htmx?.process?.(replacement);
    } catch (error) {
      console.warn('Tauriel fallback morph could not process the replacement', error);
    }
  }

  async function morph(target, html, snapshot) {
    try {
      await globalThis.htmx.swap({
        text: html,
        sourceElement: target,
        target,
        swap: 'outerMorph',
        transition: false,
      });
    } catch (error) {
      console.warn('Tauriel is using its DOM morph fallback', error);
      fallbackMorph(target, html, snapshot);
    }
  }

  function parsePayload(event) {
    const value = event.detail?.value ?? event.detail?.data ?? event.detail?.message?.text ?? event.detail;
    if (typeof value !== 'string') return value ?? {};
    try {
      return JSON.parse(value);
    } catch (_) {
      return {};
    }
  }

  function announceDomUpdate(kind, startedAt) {
    const elapsedMs = performance.now() - startedAt;
    document.dispatchEvent(new CustomEvent('tauriel:dom-updated', { detail: { kind, elapsedMs, maxLocalUpdateMs } }));
  }

  async function refreshPage(payload = {}) {
    if (payload.requestId && selfRequestIds.delete(payload.requestId)) return false;
    const startedAt = performance.now();
    const requestId = nextRequestId();
    rememberRequestId(requestId);
    const response = await fetch(globalThis.location.href, {
      credentials: 'same-origin',
      headers: { 'X-Tauriel-Request-ID': requestId },
    });
    if (!response.ok) throw new Error(`Tauriel refresh failed: ${response.status}`);
    const snapshot = captureUiState();
    await morph(document.body, await response.text(), snapshot);
    restoreUiState(snapshot);
    announceDomUpdate('refresh', startedAt);
    return true;
  }

  async function applyStreamAction(payload) {
    const target = payload?.target ? document.getElementById(payload.target) : null;
    if (!target) return false;
    const startedAt = performance.now();
    const snapshot = captureUiState();
    const html = payload.html ?? '';
    switch (payload.action) {
      case 'append':
        target.insertAdjacentHTML('beforeend', html);
        break;
      case 'prepend':
        target.insertAdjacentHTML('afterbegin', html);
        break;
      case 'before':
        target.insertAdjacentHTML('beforebegin', html);
        break;
      case 'after':
        target.insertAdjacentHTML('afterend', html);
        break;
      case 'replace':
        target.outerHTML = html;
        break;
      case 'update':
        target.innerHTML = html;
        break;
      case 'remove':
        target.remove();
        break;
      case 'morph':
        await morph(target, html, snapshot);
        break;
      default:
        return false;
    }
    restoreUiState(snapshot);
    announceDomUpdate('stream-action', startedAt);
    return true;
  }

  document.addEventListener('htmx:config:request', attachRequestHeaders);
  document.addEventListener('htmx:before:swap', () => {
    uiSnapshot = captureUiState();
  });
  document.addEventListener('htmx:after:settle', () => restoreUiState(uiSnapshot));
  document.addEventListener('htmx:sse:after:connection', (event) => {
    if ((event.detail?.connection?.attempt ?? 0) > 0) void refreshPage();
  });
  document.addEventListener('refresh', (event) => void refreshPage(parsePayload(event)));
  document.addEventListener('stream-action', (event) => void applyStreamAction(parsePayload(event)));

  configureHtmx();
  document.addEventListener('htmx:after:process', configureHtmx, { once: true });

  globalThis.Tauriel = Object.freeze({
    applyStreamAction,
    captureUiState,
    maxLocalUpdateMs,
    refreshPage,
    restoreUiState,
  });
})();
