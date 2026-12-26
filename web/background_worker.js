// Dedicated Web Worker to keep VANET background heartbeat ticks running
// without standard main-thread background tab timer clamping.
let timerId = null;

self.onmessage = function (e) {
  const data = e.data || {};
  if (data.type === 'start') {
    const intervalMs = Math.max(5000, Number(data.intervalMs) || 10000);
    if (timerId !== null) clearInterval(timerId);
    // Emit an immediate tick so background state activates right away
    self.postMessage({ type: 'tick', timestamp: Date.now() });
    timerId = setInterval(function () {
      self.postMessage({ type: 'tick', timestamp: Date.now() });
    }, intervalMs);
    self.postMessage({ type: 'started', intervalMs: intervalMs });
  } else if (data.type === 'stop') {
    if (timerId !== null) {
      clearInterval(timerId);
      timerId = null;
    }
    self.postMessage({ type: 'stopped' });
  }
};
