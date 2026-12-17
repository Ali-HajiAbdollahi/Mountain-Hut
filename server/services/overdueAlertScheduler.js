export function startOverdueAlertScheduler(check, intervalMs) {
  const controller = new AbortController();
  let timer;
  let running;

  function schedule(delay) {
    timer = setTimeout(() => {
      running = Promise.resolve()
        .then(() => check(controller.signal))
        .catch(error => {
          console.error('Overdue alert check failed', { code: error?.code ?? 'OVERDUE_CHECK_ERROR' });
        })
        .finally(() => {
          if (!controller.signal.aborted) schedule(intervalMs);
        });
    }, delay);
    timer.unref();
  }

  schedule(0);
  return {
    async stop() {
      controller.abort();
      clearTimeout(timer);
      await running;
    },
  };
}
