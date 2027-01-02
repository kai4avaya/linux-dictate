//! dictate-stream MODEL.tzf SILERO_VAD.onnx BEHIND: raw 16 kHz mono s16le audio on stdin, text on stdout.
//! Each line is the next piece of text to type exactly as it is, spaces included; nothing is ever revised.
//! BEHIND: how many later words must have been heard before a word is typed, or "sentence" to type only
//! finished sentences.
mod live;

use std::io::{self, Read, Write};
use std::sync::mpsc;
use std::{env, process, thread};

use live::Live;
use tinyasr::{Models, Session};

fn main() {
    if let Err(e) = run() {
        eprintln!("dictate-stream: {e}");
        process::exit(1);
    }
}

fn run() -> Result<(), String> {
    let args: Vec<String> = env::args().skip(1).collect();
    let [model, vad, behind] = args.as_slice() else {
        return Err("usage: dictate-stream MODEL.tzf SILERO_VAD.onnx BEHIND|sentence < audio.s16le".into());
    };
    let behind = match behind.as_str() {
        "sentence" => usize::MAX,
        n => n.parse().map_err(|_| format!("not a number of words or \"sentence\": {n}"))?,
    };
    let mut live = Live::new(behind);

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
        for event in session.push(&pcm) {
            emit(&live.on(&event))?;
        }
    }
    for event in session.finish() {
        emit(&live.on(&event))?;
    }
    emit(live.end())
}

fn emit(text: &str) -> Result<(), String> {
    if text.is_empty() {
        return Ok(());
    }
    let mut out = io::stdout().lock();
    writeln!(out, "{text}").and_then(|()| out.flush()).map_err(|e| e.to_string())
}
