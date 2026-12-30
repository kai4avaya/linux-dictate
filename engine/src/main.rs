//! dictate-stream MODEL.tzf SILERO_VAD.onnx: raw 16 kHz mono s16le audio on stdin, final text on stdout.
//! One line per finished sentence; a line is never revised, so it can be typed straight away.
use std::io::{self, Read, Write};
use std::sync::mpsc;
use std::{env, process, thread};

use tinyasr::{Event, Models, Session, Word};

fn main() {
    if let Err(e) = run() {
        eprintln!("dictate-stream: {e}");
        process::exit(1);
    }
}

fn run() -> Result<(), String> {
    let args: Vec<String> = env::args().skip(1).collect();
    let [model, vad] = args.as_slice() else {
        return Err("usage: dictate-stream MODEL.tzf SILERO_VAD.onnx < audio.s16le".into());
    };

    // Read on a separate thread from the start: speech during model loading or a slow decode is
    // queued here instead of overflowing the pipe and being dropped by the recorder.
    let (tx, rx) = mpsc::channel::<Vec<u8>>();
    thread::spawn(move || {
        let mut stdin = io::stdin().lock();
        let mut buf = [0u8; 3200]; // 100 ms
        loop {
            match stdin.read(&mut buf) {
                Ok(0) => break,
                Ok(n) => {
                    if tx.send(buf[..n].to_vec()).is_err() {
                        break;
                    }
                }
                Err(e) if e.kind() == io::ErrorKind::Interrupted => {}
                Err(_) => break,
            }
        }
    });

    let mut models = Models::load_file(model, vad)?;
    models.set_threads(thread::available_parallelism().map_or(1, |n| n.get().div_ceil(2)).min(4));
    let mut session = Session::new(&models, "en", Default::default())?;

    let mut bytes: Vec<u8> = Vec::new(); // a read can end in the middle of a sample
    for chunk in rx {
        bytes.extend(chunk);
        let whole = bytes.len() / 2 * 2;
        let pcm: Vec<f32> = bytes[..whole]
            .chunks_exact(2)
            .map(|b| i16::from_le_bytes([b[0], b[1]]) as f32 / 32768.0)
            .collect();
        bytes.drain(..whole);
        emit(session.push(&pcm))?;
    }
    emit(session.finish())
}

fn emit(events: Vec<Event>) -> Result<(), String> {
    let mut out = io::stdout().lock();
    for event in events {
        if let Event::Commit(words) = event {
            let text = clean(&words);
            if !text.is_empty() {
                writeln!(out, "{text}").and_then(|()| out.flush()).map_err(|e| e.to_string())?;
            }
        }
    }
    Ok(())
}

/// Words as one line of plain text. ydotool types only ASCII, so typographic marks are replaced; the
/// "..." the model puts on speech cut off mid-sentence is dropped.
fn clean(words: &[Word]) -> String {
    let mut text = String::new();
    for w in words {
        if !w.join && !text.is_empty() {
            text.push(' ');
        }
        text.push_str(&w.text);
    }
    let text = text
        .replace(['\u{2018}', '\u{2019}'], "'")
        .replace(['\u{201c}', '\u{201d}', '\u{ab}', '\u{bb}'], "\"")
        .replace(['\u{2013}', '\u{2014}'], "-")
        .replace('\u{2026}', "...")
        .replace('\n', " ");
    text.trim().trim_end_matches("...").trim_end().to_string()
}

#[cfg(test)]
mod tests {
    use super::*;

    fn words(ws: &[&str]) -> Vec<Word> {
        ws.iter().map(|w| Word { text: w.to_string(), start: 0.0, end: 0.0, join: false }).collect()
    }

    #[test]
    fn cleans_text() {
        assert_eq!(clean(&words(&["Hello,", "world."])), "Hello, world.");
        assert_eq!(clean(&words(&["and", "then..."])), "and then");
        assert_eq!(clean(&words(&["It\u{2019}s", "\u{201c}fine\u{201d}\u{2026}"])), "It's \"fine\"");
        assert_eq!(clean(&words(&["..."])), "");
    }
}
