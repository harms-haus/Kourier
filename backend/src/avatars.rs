//! Pictures of people, from the phone.

use std::collections::{HashMap, HashSet};
use std::future::Future;
use std::path::PathBuf;
use std::sync::{Mutex, MutexGuard, PoisonError};
use std::time::{Duration, Instant};

use tokio::sync::watch;
use tokio::task::JoinSet;

use crate::media::Cache;
use crate::model::AvatarId;
use crate::picture;

/// How long to leave a phone alone that did not answer, unless it comes back earlier.
const PAUSE: Duration = Duration::from_secs(60);
/// The same for a person the phone gave only an error for.
const REFUSED_PAUSE: Duration = Duration::from_secs(600);
/// How many people to ask for alone at the same time.
const AT_ONCE: usize = 4;

/// The phone has one call for each kind of id.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum By {
    Participant,
    Contact,
}

impl By {
    fn id(self, person: &AvatarId) -> &str {
        match self {
            By::Participant => &person.participant,
            By::Contact => &person.contact,
        }
    }
}

/// An id, and the picture for it. The picture is empty for people without one.
pub(crate) type Thumbnail = (String, Vec<u8>);

/// Why there is no answer. The words go to the log, so they are always the same ones.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub(crate) enum Fault {
    /// Nothing gets through, so more questions make no sense now.
    Away(&'static str),
    /// The phone gave an error for this question. It may answer the next one.
    Refused,
}

#[derive(Default)]
pub(crate) struct Avatars {
    /// `None` for people without a picture. Those the phone gave no answer for are not in here.
    known: Mutex<HashMap<AvatarId, Option<PathBuf>>>,
    refused: Mutex<HashMap<AvatarId, Instant>>,
    failed_at: Mutex<Option<Instant>>,
    /// Several lists want the same people at the same time.
    asking: tokio::sync::Mutex<()>,
    /// Changes when there are new pictures in `known`.
    news: watch::Sender<()>,
}

fn lock<T>(mutex: &Mutex<T>) -> MutexGuard<'_, T> {
    mutex.lock().unwrap_or_else(PoisonError::into_inner)
}

impl Avatars {
    /// Calls `show` with the pictures that are there, and again whenever the phone gave more of them.
    pub async fn get<F, A>(
        &self,
        ids: &[AvatarId],
        cache: &Cache,
        ask: F,
        mut show: impl FnMut(HashMap<AvatarId, PathBuf>),
    ) where
        F: Fn(By, Vec<String>) -> A,
        A: Future<Output = Result<Vec<Thumbnail>, Fault>> + Send + 'static,
    {
        let mut news = self.news.subscribe();
        let mut work = std::pin::pin!(self.fetch_missing(ids, cache, ask));
        let mut shown = HashSet::new();
        let mut working = true;
        while working {
            let new = self.pictures(ids.iter().filter(|id| !shown.contains(*id)));
            if !new.is_empty() {
                shown.extend(new.keys().cloned());
                show(new);
            }
            working = tokio::select! {
                biased;
                Ok(()) = news.changed() => true,
                () = &mut work => false,
            };
        }
        let rest = self.pictures(ids.iter().filter(|id| !shown.contains(*id)));
        if !rest.is_empty() {
            show(rest);
        }
    }

    fn pictures<'a>(&self, ids: impl Iterator<Item = &'a AvatarId>) -> HashMap<AvatarId, PathBuf> {
        let known = lock(&self.known);
        ids.filter_map(|id| Some((id.clone(), known.get(id)?.clone()?))).collect()
    }

    fn missing(&self, ids: &[AvatarId]) -> Vec<AvatarId> {
        let known = lock(&self.known);
        let refused = lock(&self.refused);
        let mut seen = HashSet::new();
        let is_missing = |id: &AvatarId| {
            !known.contains_key(id) && refused.get(id).is_none_or(|at| at.elapsed() >= REFUSED_PAUSE)
        };
        ids.iter().filter(|id| is_missing(id) && seen.insert(*id)).cloned().collect()
    }

    async fn fetch_missing<F, A>(&self, ids: &[AvatarId], cache: &Cache, ask: F)
    where
        F: Fn(By, Vec<String>) -> A,
        A: Future<Output = Result<Vec<Thumbnail>, Fault>> + Send + 'static,
    {
        if self.missing(ids).is_empty() {
            return;
        }
        let _asking = self.asking.lock().await;
        // Another list may have asked in the meantime.
        let ids = self.missing(ids);
        if ids.is_empty() || lock(&self.failed_at).is_some_and(|at| at.elapsed() < PAUSE) {
            return;
        }
        let mut round = Round::new(self, cache);
        let result = round.run(&ids, ask).await;
        *lock(&self.failed_at) = result.is_err().then(Instant::now);
        // Only counts. Names, ids and numbers have no place in a log.
        eprintln!(
            "avatars: asked {}, answered {}, refused {}, with image {}, saved {} ({} only when asked alone, {} only by contact id)",
            ids.len(),
            round.answered.len(),
            round.refused.len(),
            round.with_image.len(),
            round.saved,
            round.alone,
            round.by_contact,
        );
        if let Err(why) = result {
            eprintln!("avatars: {why}");
        }
    }

    /// The phone is back.
    pub fn try_again(&self) {
        *lock(&self.failed_at) = None;
        lock(&self.refused).clear();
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

/// The questions about some people, and what came of them.
struct Round<'a> {
    avatars: &'a Avatars,
    cache: &'a Cache,
    /// Those that were in some answer, with or without a picture
    answered: HashSet<AvatarId>,
    with_image: HashSet<AvatarId>,
    /// Those with an error to a question about them alone
    refused: HashSet<AvatarId>,
    saved: usize,
    /// How many pictures only the second and the third way brought
    alone: usize,
    by_contact: usize,
}

impl<'a> Round<'a> {
    fn new(avatars: &'a Avatars, cache: &'a Cache) -> Self {
        Round {
            avatars,
            cache,
            answered: HashSet::new(),
            with_image: HashSet::new(),
            refused: HashSet::new(),
            saved: 0,
            alone: 0,
            by_contact: 0,
        }
    }

    /// Asks by participant id, like the web app. The phone leaves people out of an answer about
    /// several, although it has their pictures, so those get a question of their own. The contact id
    /// is the last resort. When nothing gets through, whoever is left can be asked for again.
    async fn run<F, A>(&mut self, ids: &[AvatarId], ask: F) -> Result<(), &'static str>
    where
        F: Fn(By, Vec<String>) -> A,
        A: Future<Output = Result<Vec<Thumbnail>, Fault>> + Send + 'static,
    {
        let people: Vec<&AvatarId> = ids.iter().filter(|id| !id.participant.is_empty()).collect();
        self.ask_together(By::Participant, &people, &ask).await?;
        if people.len() > 1 {
            let left_out: Vec<_> = people.into_iter().filter(|id| !self.answered.contains(*id)).collect();
            self.alone = self.ask_alone(By::Participant, &left_out, &ask).await?;
        }

        let people: Vec<&AvatarId> =
            ids.iter().filter(|id| !id.contact.is_empty() && !self.with_image.contains(*id)).collect();
        let before = self.with_image.len();
        let refused = self.ask_together(By::Contact, &people, &ask).await?;
        if refused && people.len() > 1 {
            // One of them is enough for that.
            self.ask_alone(By::Contact, &people, &ask).await?;
        }
        self.by_contact = self.with_image.len() - before;

        let mut known = lock(&self.avatars.known);
        for id in ids.iter().filter(|id| !self.with_image.contains(*id) && !self.refused.contains(*id)) {
            known.insert(id.clone(), None);
        }
        let now = Instant::now();
        let refused = self.refused.iter().filter(|id| !self.with_image.contains(*id));
        lock(&self.avatars.refused).extend(refused.map(|id| (id.clone(), now)));
        Ok(())
    }

    /// Returns whether the phone refused the question.
    async fn ask_together<F, A>(&mut self, by: By, people: &[&AvatarId], ask: &F) -> Result<bool, &'static str>
    where
        F: Fn(By, Vec<String>) -> A,
        A: Future<Output = Result<Vec<Thumbnail>, Fault>>,
    {
        if people.is_empty() {
            return Ok(false);
        }
        match ask(by, people.iter().map(|id| by.id(id).to_owned()).collect()).await {
            Ok(found) => self.take(by, people, found),
            Err(Fault::Away(why)) => return Err(why),
            Err(Fault::Refused) => {
                if let [only] = people {
                    self.refused.insert((*only).clone());
                }
                return Ok(true);
            }
        }
        Ok(false)
    }

    /// Goes on after an error for one person. Returns how many pictures this brought.
    async fn ask_alone<F, A>(&mut self, by: By, people: &[&AvatarId], ask: &F) -> Result<usize, &'static str>
    where
        F: Fn(By, Vec<String>) -> A,
        A: Future<Output = Result<Vec<Thumbnail>, Fault>> + Send + 'static,
    {
        let before = self.with_image.len();
        for some in people.chunks(AT_ONCE) {
            let mut questions = JoinSet::new();
            for &id in some {
                let (question, id) = (ask(by, vec![by.id(id).to_owned()]), id.clone());
                questions.spawn(async move { (question.await, id) });
            }
            let mut away = None;
            while let Some(answer) = questions.join_next().await {
                match answer {
                    Ok((Ok(found), id)) => self.take(by, &[&id], found),
                    Ok((Err(Fault::Refused), id)) => drop(self.refused.insert(id)),
                    Ok((Err(Fault::Away(why)), _)) => away = Some(why),
                    Err(_) => away = Some("a question ended early"),
                }
            }
            if let Some(why) = away {
                return Err(why);
            }
        }
        Ok(self.with_image.len() - before)
    }

    /// Keeps the pictures in an answer, and lets the lists show them.
    fn take(&mut self, by: By, asked: &[&AvatarId], found: Vec<Thumbnail>) {
        for (key, image) in found {
            for &id in asked.iter().filter(|id| by.id(id) == key) {
                self.answered.insert(id.clone());
                if !image.is_empty() && self.with_image.insert(id.clone()) {
                    let path = save(self.cache, id, &image);
                    self.saved += usize::from(path.is_some());
                    lock(&self.avatars.known).insert(id.clone(), path);
                }
            }
        }
        self.avatars.news.send_replace(());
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
        /// Gives an error for every question with one of these ids
        refuses: Vec<&'static str>,
        asked: Arc<Mutex<Vec<Question>>>,
    }

    impl Phone {
        fn answer(&self, by: By, ids: Vec<String>) -> impl Future<Output = Result<Vec<Thumbnail>, Fault>> + use<> {
            lock(&self.asked).push((by, ids.clone()));
            let is_silent = self.silent.contains(&(by, ids.clone()));
            let is_refused = ids.iter().any(|id| self.refuses.contains(&id.as_str()));
            let several = ids.len() > 1;
            let known = ids.into_iter().filter(|id| !(several && self.shy.contains(&id.as_str())));
            let found = known.map(|id| {
                let image = if self.pictures.contains(&id.as_str()) { picture::png(9, 9) } else { vec![] };
                (id, image)
            });
            let found: Vec<_> = found.collect();
            async move {
                match (is_silent, is_refused) {
                    (true, _) => Err(Fault::Away("silent")),
                    (_, true) => Err(Fault::Refused),
                    _ => Ok(found),
                }
            }
        }

        async fn get(&self, avatars: &Avatars, cache: &Cache, ids: &[AvatarId]) -> Vec<String> {
            let mut found = HashMap::new();
            avatars.get(ids, cache, |by, ids| self.answer(by, ids), |new| found.extend(new)).await;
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

    /// 40 people, all left out of the first answer or refused with it, and one that only gives errors.
    #[tokio::test]
    async fn an_error_for_one_person_stops_nobody_else() {
        let names: Vec<&'static str> = (0..40).map(|i| &*i.to_string().leak()).collect();
        let last = "c39";
        for (name, refuses) in [("refused", vec!["2"]), ("refused-contact", vec!["2", "c2"])] {
            let (avatars, cache) = setup(name);
            let pictures: Vec<_> = names[3..39].iter().copied().chain([last]).collect();
            let phone = Phone { pictures, shy: names.clone(), refuses, ..Default::default() };
            let mut expected: Vec<_> = names[3..].to_vec();
            expected.sort();
            assert_eq!(phone.get(&avatars, &cache, &people(&names)).await, expected, "{name}");
            let questions = phone.questions();
            let alone = questions.iter().filter(|(by, ids)| *by == By::Participant && ids.len() == 1);
            assert_eq!(alone.count(), 40, "{name}");

            phone.get(&avatars, &cache, &people(&names)).await;
            assert_eq!(phone.questions(), [], "{name}: not again for a while");
            avatars.try_again();
            phone.get(&avatars, &cache, &people(&names)).await;
            assert_eq!(phone.questions()[0], by(By::Participant, &["2"]), "{name}: but it is not taken for none");
            cache.clear().unwrap();
        }
    }

    #[tokio::test]
    async fn a_silent_phone_stops_the_round() {
        let (avatars, cache) = setup("stops");
        let names = ["1", "2", "3", "4", "5", "6"];
        let silent = vec![by(By::Participant, &["2"])];
        let phone = Phone { pictures: vec!["1", "5"], shy: names.to_vec(), silent, ..Default::default() };
        assert_eq!(phone.get(&avatars, &cache, &people(&names)).await, ["1"]);
        assert_eq!(phone.questions().len(), 5, "all together, and the first four alone");
        cache.clear().unwrap();
    }

    /// Also to a list that waits for the questions of another one.
    #[tokio::test]
    async fn pictures_show_before_the_last_question_is_answered() {
        let (avatars, cache) = setup("at-once");
        let phone = Phone { pictures: vec!["1", "2"], shy: vec!["2"], ..Default::default() };
        let (first_shown, second_shown) = (tokio::sync::Notify::new(), tokio::sync::Notify::new());
        let release = Arc::new(tokio::sync::Notify::new());
        let ask = |by, ids: Vec<String>| {
            let waits = ids == ["2"];
            let (answer, release) = (phone.answer(by, ids), release.clone());
            async move {
                if waits {
                    release.notified().await;
                }
                answer.await
            }
        };
        let ids = people(&["1", "2"]);
        let names = |found: HashMap<AvatarId, PathBuf>| found.into_keys().map(|id| id.participant).collect::<Vec<_>>();
        let (mut first, mut second) = (vec![], vec![]);
        let all = async {
            tokio::join!(
                avatars.get(&ids, &cache, ask, |new| { first.push(names(new)); first_shown.notify_one() }),
                avatars.get(&ids, &cache, ask, |new| { second.push(names(new)); second_shown.notify_one() }),
                async {
                    first_shown.notified().await;
                    second_shown.notified().await;
                    release.notify_one();
                },
            )
        };
        tokio::time::timeout(Duration::from_secs(10), all).await.expect("shown while a question is open");
        assert_eq!(first, [["1"], ["2"]]);
        assert_eq!(second, [["1"], ["2"]]);
        cache.clear().unwrap();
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
        avatars.get(&people(&["1"]), &cache, ask, |_| panic!("nothing to show")).await;
        cache.clear().unwrap();
    }
}
