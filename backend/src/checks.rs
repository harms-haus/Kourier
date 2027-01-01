//! Keeps count of the pictures that Qt decodes on other threads, so that they end before Qt does.

use std::sync::atomic::{AtomicBool, Ordering::Relaxed};
use std::sync::{Arc, Condvar, Mutex, MutexGuard, PoisonError};
use std::time::Duration;

/// Most at the same time. Each can need some hundred megabytes.
const MOST: usize = 2;

#[derive(Default)]
struct Running {
    /// One for each check. Setting it asks the check to stop.
    stops: Vec<Arc<AtomicBool>>,
    closed: bool,
}

#[derive(Default)]
pub struct Checks {
    running: Mutex<Running>,
    ended: Condvar,
}

/// Hold it for as long as the check uses Qt, also while it is being stopped.
pub struct Check<'a> {
    checks: &'a Checks,
    stop: Arc<AtomicBool>,
}

impl Checks {
    fn running(&self) -> MutexGuard<'_, Running> {
        self.running.lock().unwrap_or_else(PoisonError::into_inner)
    }

    /// Returns nothing when enough are running. `stop` can be the same for several.
    pub fn start(&self, stop: &Arc<AtomicBool>) -> Option<Check<'_>> {
        let mut running = self.running();
        if running.closed || running.stops.len() >= MOST {
            return None;
        }
        running.stops.push(stop.clone());
        Some(Check { checks: self, stop: stop.clone() })
    }

    /// Asks all to stop and takes no more.
    pub(crate) fn stop(&self) {
        let mut running = self.running();
        running.closed = true;
        running.stops.iter().for_each(|stop| stop.store(true, Relaxed));
    }

    /// Returns whether all have ended in time.
    pub(crate) fn wait(&self, most: Duration) -> bool {
        let waited = self.ended.wait_timeout_while(self.running(), most, |running| !running.stops.is_empty());
        waited.unwrap_or_else(PoisonError::into_inner).0.stops.is_empty()
    }
}

impl Drop for Check<'_> {
    fn drop(&mut self) {
        let mut running = self.checks.running();
        if let Some(at) = running.stops.iter().position(|stop| Arc::ptr_eq(stop, &self.stop)) {
            running.stops.swap_remove(at);
        }
        self.checks.ended.notify_all();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::time::Instant;

    const LONG: Duration = Duration::from_secs(20);

    #[test]
    fn only_some_run_at_once() {
        let (checks, stop) = (Checks::default(), Arc::default());
        let first = checks.start(&stop).unwrap();
        let _second = checks.start(&stop).unwrap();
        assert!(checks.start(&stop).is_none());
        drop(first);
        assert!(checks.start(&stop).is_some());
    }

    #[test]
    fn stopping_reaches_all_and_waits_for_them() {
        let checks = Checks::default();
        let stops = [Arc::new(AtomicBool::new(false)), Arc::default()];
        std::thread::scope(|scope| {
            for stop in &stops {
                let check = checks.start(stop).unwrap();
                scope.spawn(move || {
                    while !stop.load(Relaxed) {
                        std::thread::yield_now();
                    }
                    std::thread::sleep(Duration::from_millis(50));
                    drop(check);
                });
            }
            let start = Instant::now();
            checks.stop();
            assert!(checks.wait(LONG));
            assert!(start.elapsed() >= Duration::from_millis(50) && start.elapsed() < LONG);
        });
        assert!(checks.start(&stops[0]).is_none(), "none may start after that");
    }

    #[test]
    fn one_that_does_not_stop_is_not_waited_for_long() {
        let checks = Checks::default();
        let _stuck = checks.start(&Arc::default());
        checks.stop();
        assert!(!checks.wait(Duration::from_millis(20)));
    }
}
