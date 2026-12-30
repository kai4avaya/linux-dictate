//! Live typing: words go out once they have settled, before their sentence is final. Typed text is never
//! taken back, so the later, better version of a sentence only adds what is still missing.
use tinyasr::{Event, Word};

pub struct Live {
    /// A word is typed once at least this many words have been heard after it.
    behind: usize,
    /// Words typed since the last final sentence, as typed.
    typed: Vec<String>,
    any: bool,
}

impl Live {
    pub fn new(behind: usize) -> Live {
        Live { behind, typed: Vec::new(), any: false }
    }

    /// The text to type now; "" if nothing.
    pub fn on(&mut self, event: &Event) -> String {
        let plain = |ws: &[Word]| ws.iter().map(plain).filter(|w| !w.is_empty()).collect::<Vec<_>>();
        match event {
            Event::Commit(words) => self.commit(&plain(words)),
            Event::Partial { open, tail } => self.partial(&plain(open), tail.len()),
            _ => String::new(),
        }
    }

    /// Ends the session: a space, so that the next dictation does not run into this one.
    pub fn end(&self) -> &'static str {
        if self.any { " " } else { "" }
    }

    fn partial(&mut self, open: &[String], tail: usize) -> String {
        let settled = (open.len() + tail).saturating_sub(self.behind).min(open.len());
        let words = &open[..settled];
        let (t, w) = overlap(&self.typed, words);
        if t < self.typed.len() {
            return String::new(); // nothing beyond what is typed
        }
        let new = &words[w..];
        self.typed.extend_from_slice(new);
        self.write(new)
    }

    fn commit(&mut self, words: &[String]) -> String {
        let (t, w) = overlap(&self.typed, words);
        let mut out = String::new();
        // the last typed word may have got its full stop only now
        if t == self.typed.len() && t > 0 && w > 0 {
            if let Some(mark) = words[w - 1].strip_prefix(self.typed[t - 1].as_str()) {
                if mark.chars().all(|c| c.is_ascii_punctuation()) {
                    out.push_str(mark);
                }
            }
        }
        self.typed.drain(..t); // words typed already from the next sentence stay
        out + &self.write(&words[w..])
    }

    fn write(&mut self, words: &[String]) -> String {
        let mut out = String::new();
        for w in words {
            if self.any {
                out.push(' ');
            }
            out.push_str(w);
            self.any = true;
        }
        out
    }
}

/// A word as plain text. ydotool types only ASCII, so typographic marks are replaced; the "..." the
/// model puts on speech cut off mid-sentence is dropped.
pub fn plain(w: &Word) -> String {
    let text = w
        .text
        .replace(['\u{2018}', '\u{2019}'], "'")
        .replace(['\u{201c}', '\u{201d}', '\u{ab}', '\u{bb}'], "\"")
        .replace(['\u{2013}', '\u{2014}'], "-")
        .replace('\u{2026}', "...")
        .replace('\n', " ");
    text.trim().trim_end_matches("...").to_string()
}

/// How far two versions of the same speech cover each other: the words (of `a`, of `b`) up to where the
/// shorter one ends, with the fewest differences between them. One of the two is always used up.
fn overlap(a: &[String], b: &[String]) -> (usize, usize) {
    let key = |s: &String| s.chars().filter(|c| c.is_alphanumeric()).flat_map(char::to_lowercase).collect::<String>();
    let (ka, kb): (Vec<_>, Vec<_>) = (a.iter().map(key).collect(), b.iter().map(key).collect());
    let mut row: Vec<usize> = (0..=b.len()).collect();
    let mut best = (usize::MAX, 0, 0, 0);
    for i in 0..=a.len() {
        if i > 0 {
            let mut diag = row[0];
            row[0] = i;
            for j in 1..=b.len() {
                let cost = (diag + (ka[i - 1] != kb[j - 1]) as usize).min(row[j] + 1).min(row[j - 1] + 1);
                diag = row[j];
                row[j] = cost;
            }
        }
        for j in 0..=b.len() {
            if i == a.len() || j == b.len() {
                best = best.min((row[j], i.abs_diff(j), i, j));
            }
        }
    }
    (best.2, best.3)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn words(s: &str) -> Vec<Word> {
        s.split_whitespace().map(|w| Word { text: w.into(), start: 0.0, end: 0.0, join: false }).collect()
    }
    fn open(s: &str) -> Event {
        Event::Partial { open: words(s), tail: vec![] }
    }

    #[test]
    fn plain_text() {
        let p = |s: &str| plain(&words(s)[0]);
        assert_eq!(p("It\u{2019}s"), "It's");
        assert_eq!(p("\u{201c}fine\u{201d}"), "\"fine\"");
        assert_eq!(p("then..."), "then");
        assert_eq!(p("..."), "");
    }

    #[test]
    fn waits_for_later_words_then_only_adds() {
        let mut l = Live::new(2);
        assert_eq!(l.on(&open("The mane")), "");
        assert_eq!(l.on(&open("The main local")), "The");
        assert_eq!(l.on(&open("The main local beer")), " main");
        assert_eq!(l.on(&open("The main local")), "");
        assert_eq!(l.on(&Event::Commit(words("The main local beer is good."))), " local beer is good.");
        assert_eq!(l.on(&Event::Commit(words("Yes."))), " Yes.");
        assert_eq!(l.end(), " ");
    }

    #[test]
    fn unsure_newest_words_count_as_heard() {
        let mut l = Live::new(2);
        assert_eq!(l.on(&Event::Partial { open: words("The main"), tail: words("local beer is") }), "The main");
    }

    #[test]
    fn a_later_change_does_not_repeat_words() {
        let mut l = Live::new(1);
        assert_eq!(l.on(&open("I saw a mane there")), "I saw a mane");
        assert_eq!(l.on(&Event::Commit(words("I saw a man there today."))), " there today.");
    }

    #[test]
    fn full_stop_is_added_late() {
        let mut l = Live::new(0);
        assert_eq!(l.on(&open("all done")), "all done");
        assert_eq!(l.on(&Event::Commit(words("All done."))), ".");
    }

    #[test]
    fn words_of_the_next_sentence_survive_a_commit() {
        let mut l = Live::new(1);
        assert_eq!(l.on(&open("Go home. Now stand aside")), "Go home. Now stand");
        assert_eq!(l.on(&Event::Commit(words("Go home."))), "");
        assert_eq!(l.on(&Event::Commit(words("Now stand aside."))), " aside.");
    }

    #[test]
    fn silence_types_nothing() {
        assert_eq!(Live::new(3).end(), "");
    }
}
