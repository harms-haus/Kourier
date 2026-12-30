//! Runs one background task at a time.

use std::future::Future;
use std::sync::{Mutex, PoisonError};

use gmessages_proto::CancelToken;
use tokio::runtime::Handle;
use tokio::task::JoinHandle;

/// Holds the current task. Each task has its own cancel token, and a new one starts only
/// after the one it replaces has ended.
#[derive(Default)]
pub struct Slot(Mutex<Option<Running>>);

struct Running {
    cancel: CancelToken,
    task: JoinHandle<()>,
}

impl Slot {
    /// Cancels the current task, if any, and queues a new one behind it.
    pub fn replace<F, Fut>(&self, runtime: &Handle, run: F)
    where
        F: FnOnce(CancelToken) -> Fut + Send + 'static,
        Fut: Future<Output = ()> + Send + 'static,
    {
        let mut current = self.0.lock().unwrap_or_else(PoisonError::into_inner);
        let previous = current.take();
        if let Some(p) = &previous {
            p.cancel.cancel();
        }
        let cancel = CancelToken::new();
        let token = cancel.clone();
        let task = runtime.spawn(async move {
            if let Some(p) = previous {
                let _ = p.task.await;
            }
            if !token.is_cancelled() {
                run(token).await;
            }
        });
        *current = Some(Running { cancel, task });
    }

    /// Cancels the current task and waits for it to end.
    pub async fn stop(&self) {
        let current = self.0.lock().unwrap_or_else(PoisonError::into_inner).take();
        if let Some(r) = current {
            r.cancel.cancel();
            let _ = r.task.await;
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Arc;
    use std::sync::atomic::{AtomicUsize, Ordering::SeqCst};
    use std::time::Duration;

    /// Logging out and straight back in used to leave two loops running.
    #[tokio::test]
    async fn stop_then_start_never_overlaps() {
        let slot = Slot::default();
        let (alive, most, runs) = (
            Arc::new(AtomicUsize::new(0)),
            Arc::new(AtomicUsize::new(0)),
            Arc::new(AtomicUsize::new(0)),
        );
        let start = || {
            let (alive, most, runs) = (alive.clone(), most.clone(), runs.clone());
            slot.replace(&Handle::current(), move |cancel| async move {
                runs.fetch_add(1, SeqCst);
                most.fetch_max(alive.fetch_add(1, SeqCst) + 1, SeqCst);
                cancel.cancelled().await;
                // Slow to notice, as a network call would be.
                tokio::time::sleep(Duration::from_millis(20)).await;
                alive.fetch_sub(1, SeqCst);
            });
        };
        start();
        tokio::time::sleep(Duration::from_millis(5)).await;
        start();
        tokio::time::sleep(Duration::from_millis(40)).await;
        assert_eq!((runs.load(SeqCst), alive.load(SeqCst)), (2, 1));
        slot.stop().await;
        assert_eq!((alive.load(SeqCst), most.load(SeqCst)), (0, 1));
    }
}
