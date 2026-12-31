//! Pictures of people, from the phone.

use std::collections::{HashMap, HashSet};
use std::future::Future;
use std::path::PathBuf;
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::{Duration, Instant};

use tokio::task::JoinSet;

use crate::media::Cache;
use crate::model::AvatarId;
use crate::picture;

/// How long to leave a phone alone that did not answer, unless it comes back earlier.
const PAUSE: Duration = Duration::from_secs(60);
/// How many people to ask for alone at the same time.
const AT_ONCE: usize = 4;

/// The phone has one call for each kind of id.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum By {
    Participant,
    Contact,
}

/// An id, and the picture for it. The picture is empty for people without one.
pub(crate) type Thumbnail = (String, Vec<u8>);

#[derive(Default)]
pub(crate) struct Avatars {
    /// `None` for people without a picture. Those the phone gave no answer for are not in here.
    known: Mutex<HashMap<AvatarId, Option<PathBuf>>>,
    failed_at: Mutex<Option<Instant>>,
    /// Several lists want the same people at the same time.
    asking: tokio::sync::Mutex<()>,
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Avatars {
    /// The pictures that are there or that the phone has. People without one are left out.
    pub async fn get<F, A>(&self, ids: &[AvatarId], cache: &Cache, ask: F) -> HashMap<AvatarId, PathBuf>
    where
        F: Fn(By, Vec<String>) -> A,
        A: Future<Output = Result<Vec<Thumbnail>, String>> + Send + 'static,
    {
        if !self.missing(ids).is_empty() {
            let _asking = self.asking.lock().await;
            // Another list may have asked in the meantime.
            let missing = self.missing(ids);
            let paused = lock(&self.failed_at).is_some_and(|at| at.elapsed() < PAUSE);
            if !missing.is_empty() && !paused {
                self.fetch(&missing, cache, ask).await;
            }
        }
        let known = lock(&self.known);
        ids.iter().filter_map(|id| Some((id.clone(), known.get(id)?.clone()?))).collect()
    }

    fn missing(&self, ids: &[AvatarId]) -> Vec<AvatarId> {
        let known = lock(&self.known);
        let mut seen = HashSet::new();
        ids.iter().filter(|id| !known.contains_key(id) && seen.insert(*id)).cloned().collect()
    }

    async fn fetch<F, A>(&self, ids: &[AvatarId], cache: &Cache, ask: F)
    where
        F: Fn(By, Vec<String>) -> A,
        A: Future<Output = Result<Vec<Thumbnail>, String>> + Send + 'static,
    {
        let mut answers = Answers::default();
        let result = answers.collect(ids, ask).await;
        *lock(&self.failed_at) = result.is_err().then(Instant::now);

        let mut saved = 0;
        for (id, image) in &answers.settled {
            let path = save(cache, id, image);
            saved += usize::from(path.is_some());
            lock(&self.known).insert(id.clone(), path);
        }
        // Only counts. Names, ids and numbers have no place in a log.
        eprintln!(
            "avatars: asked {}, answered {}, with image {}, saved {saved} ({} only when asked alone, {} only by contact id)",
            ids.len(),
            answers.answered.len(),
            answers.settled.values().filter(|image| !image.is_empty()).count(),
            answers.alone,
            answers.by_contact,
        );
        if let Err(e) = result {
            eprintln!("avatars: {e}");
        }
    }

    /// The phone is back.
    pub fn try_again(&self) {
        *lock(&self.failed_at) = None;
    }

    pub fn forget(&self) {
        lock(&self.known).clear();
        self.try_again();
    }
}

fn save(cache: &Cache, id: &AvatarId, image: &[u8]) -> Option<PathBuf> {
    let path = cache.path("avatar", &format!("{id:?}"), picture::extension(image)?);
    cache.write(&path, image).ok()?;
    Some(path)
}

/// What the phone said about each person.
#[derive(Default)]
struct Answers {
    /// Those we know enough about, with an empty picture for people without one.
    settled: HashMap<AvatarId, Vec<u8>>,
    /// Those that were in some answer, with or without a picture.
    answered: HashSet<AvatarId>,
    /// How many pictures only the second and the third way brought.
    alone: usize,
    by_contact: usize,
}

impl Answers {
    /// Asks by participant id, like the web app. The phone leaves people out of an answer about
    /// several, although it has their pictures, so those get a question of their own. The contact id
    /// is the last resort. After an error, whoever is not settled can be asked for again.
    async fn collect<F, A>(&mut self, ids: &[AvatarId], ask: F) -> Result<(), String>
    where
        F: Fn(By, Vec<String>) -> A,
        A: Future<Output = Result<Vec<Thumbnail>, String>> + Send + 'static,
    {
        let with_participant: Vec<&AvatarId> = ids.iter().filter(|id| !id.participant.is_empty()).collect();
        if !with_participant.is_empty() {
            let all = with_participant.iter().map(|id| id.participant.clone()).collect();
            self.take(By::Participant, &with_participant, ask(By::Participant, all).await?);
        }
        if with_participant.len() > 1 {
            let left_out: Vec<&AvatarId> =
                with_participant.into_iter().filter(|id| !self.answered.contains(*id)).collect();
            for some in left_out.chunks(AT_ONCE) {
                let mut questions = JoinSet::new();
                for id in some {
                    questions.spawn(ask(By::Participant, vec![id.participant.clone()]));
                }
                let mut failed = None;
                while let Some(answer) = questions.join_next().await {
                    match answer.map_err(|_| "a question ended early".to_owned()).flatten() {
                        Ok(found) => self.alone += self.take(By::Participant, some, found),
                        Err(e) => failed = Some(e),
                    }
                }
                failed.map_or(Ok(()), Err)?;
            }
        }
        let with_contact: Vec<&AvatarId> = ids
            .iter()
            .filter(|id| !id.contact.is_empty() && !self.settled.contains_key(*id))
            .collect();
        if !with_contact.is_empty() {
            let all = with_contact.iter().map(|id| id.contact.clone()).collect();
            self.by_contact = self.take(By::Contact, &with_contact, ask(By::Contact, all).await?);
        }
        for id in ids {
            self.settled.entry(id.clone()).or_default();
        }
        Ok(())
    }

    /// Keeps the pictures in an answer and counts them.
    fn take(&mut self, by: By, asked: &[&AvatarId], found: Vec<Thumbnail>) -> usize {
        let mut images = 0;
        for (key, image) in found {
            for &id in asked.iter().filter(|id| key == if by == By::Contact { &*id.contact } else { &*id.participant }) {
                self.answered.insert(id.clone());
                if !image.is_empty() {
                    images += 1;
                    self.settled.insert(id.clone(), image.clone());
                }
            }
        }
        images
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use std::sync::Arc;

    type Question = (By, Vec<String>);

    /// Stands in for the phone, and keeps what it was asked.
    #[derive(Clone, Default)]
    struct Phone {
        /// Left out of answers about several people
        shy: Vec<&'static str>,
        /// Ids of either kind with a picture
        pictures: Vec<&'static str>,
        /// Gives no answer to these questions
        silent: Vec<Question>,
        asked: Arc<Mutex<Vec<Question>>>,
    }

    impl Phone {
        fn answer(&self, by: By, ids: Vec<String>) -> impl Future<Output = Result<Vec<Thumbnail>, String>> + use<> {
            lock(&self.asked).push((by, ids.clone()));
            let is_silent = self.silent.contains(&(by, ids.clone()));
            let several = ids.len() > 1;
            let known = ids.into_iter().filter(|id| !(several && self.shy.contains(&id.as_str())));
            let found = known.map(|id| {
                let image = if self.pictures.contains(&id.as_str()) { picture::png(9, 9) } else { vec![] };
                (id, image)
            });
            let found: Vec<_> = found.collect();
            async move { if is_silent { Err("silent".into()) } else { Ok(found) } }
        }

        async fn get(&self, avatars: &Avatars, cache: &Cache, ids: &[AvatarId]) -> Vec<String> {
            let found = avatars.get(ids, cache, |by, ids| self.answer(by, ids)).await;
            assert!(found.values().all(|path| path.exists()));
            let mut found: Vec<_> = found.into_keys().map(|id| id.participant).collect();
            found.sort();
            found
        }

        fn questions(&self) -> Vec<Question> {
            std::mem::take(&mut lock(&self.asked))
        }
    }

    fn by(kind: By, ids: &[&str]) -> Question {
        (kind, ids.iter().map(|id| id.to_string()).collect())
    }

    /// Everyone has the contact id `c` and their participant id.
    fn people(ids: &[&str]) -> Vec<AvatarId> {
        ids.iter().map(|id| AvatarId { participant: id.to_string(), contact: format!("c{id}") }).collect()
    }

    fn setup(name: &str) -> (Avatars, Cache) {
        (Avatars::default(), Cache::for_test(&format!("avatars-{name}")).0)
    }

    #[tokio::test]
    async fn the_participant_id_comes_first() {
        let (avatars, cache) = setup("first");
        let phone = Phone { pictures: vec!["1", "2"], ..Default::default() };
        assert_eq!(phone.get(&avatars, &cache, &people(&["1", "2"])).await, ["1", "2"]);
        assert_eq!(phone.questions(), [by(By::Participant, &["1", "2"])]);
        phone.get(&avatars, &cache, &people(&["2", "1"])).await;
        assert_eq!(phone.questions(), [], "they are here now");
        cache.clear().unwrap();
    }

    #[tokio::test]
    async fn someone_left_out_is_asked_for_alone_once() {
        let (avatars, cache) = setup("alone");
        let phone = Phone { pictures: vec!["1", "2"], shy: vec!["2", "3"], ..Default::default() };
        assert_eq!(phone.get(&avatars, &cache, &people(&["1", "2", "3"])).await, ["1", "2"]);
        let mut questions = phone.questions();
        questions[1..3].sort_by(|a, b| a.1.cmp(&b.1));
        let expected = [
            by(By::Participant, &["1", "2", "3"]),
            by(By::Participant, &["2"]),
            by(By::Participant, &["3"]),
            by(By::Contact, &["c3"]),
        ];
        assert_eq!(questions, expected);
        phone.get(&avatars, &cache, &people(&["1", "2", "3"])).await;
        assert_eq!(phone.questions(), [], "3 has no picture, and that is known now");
        cache.clear().unwrap();
    }

    #[tokio::test]
    async fn the_contact_id_is_the_last_resort() {
        let (avatars, cache) = setup("contact");
        let phone = Phone { pictures: vec!["1", "c2"], ..Default::default() };
        let mut ids = people(&["1", "2", "3"]);
        ids[2].contact.clear();
        ids.push(AvatarId { participant: String::new(), contact: "c2".into() });
        assert_eq!(phone.get(&avatars, &cache, &ids).await, ["", "1", "2"]);
        let expected = [by(By::Participant, &["1", "2", "3"]), by(By::Contact, &["c2", "c2"])];
        assert_eq!(phone.questions(), expected);
        cache.clear().unwrap();
    }

    #[tokio::test]
    async fn no_answer_does_not_mean_no_picture() {
        let (avatars, cache) = setup("silent");
        let away = Phone { silent: vec![by(By::Participant, &["1"])], ..Default::default() };
        let back = Phone { pictures: vec!["1"], ..Default::default() };
        let ids = people(&["1"]);
        assert!(away.get(&avatars, &cache, &ids).await.is_empty());
        assert!(back.get(&avatars, &cache, &ids).await.is_empty());
        assert_eq!(back.questions(), [], "leaves the phone alone for a moment");
        avatars.try_again();
        assert_eq!(back.get(&avatars, &cache, &ids).await, ["1"]);
        cache.clear().unwrap();
    }

    #[tokio::test]
    async fn a_phone_that_stops_answering_keeps_what_it_gave() {
        let ids = people(&["1", "2", "3"]);
        for (name, silent) in [("later-alone", by(By::Participant, &["2"])), ("later-contact", by(By::Contact, &["c2", "c3"]))] {
            let (avatars, cache) = setup(name);
            let phone = Phone { pictures: vec!["1"], shy: vec!["2"], silent: vec![silent], ..Default::default() };
            assert_eq!(phone.get(&avatars, &cache, &ids).await, ["1"], "{name}");
            phone.questions();
            avatars.try_again();
            let back = Phone { pictures: vec!["2"], ..Default::default() };
            assert_eq!(back.get(&avatars, &cache, &ids).await, ["1", "2"], "{name}");
            assert_eq!(back.questions()[0], by(By::Participant, &["2", "3"]), "{name}");
            cache.clear().unwrap();
        }
    }

    #[tokio::test]
    async fn two_lists_ask_only_once() {
        let (avatars, cache) = setup("twice");
        let phone = Phone { pictures: vec!["1"], ..Default::default() };
        let ids = people(&["1"]);
        let found = tokio::join!(phone.get(&avatars, &cache, &ids), phone.get(&avatars, &cache, &ids));
        assert_eq!(found, (vec!["1".to_owned()], vec!["1".to_owned()]));
        assert_eq!(phone.questions().len(), 1);
        cache.clear().unwrap();
    }

    #[tokio::test]
    async fn a_file_that_could_fill_the_memory_is_no_picture() {
        let (avatars, cache) = setup("bad");
        let ask = |_, ids: Vec<String>| async move { Ok(vec![(ids[0].clone(), picture::png(60_000, 60_000))]) };
        assert!(avatars.get(&people(&["1"]), &cache, ask).await.is_empty());
        cache.clear().unwrap();
    }
}
