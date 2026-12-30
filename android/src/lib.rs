//! Rust FFI shim for TinyASR.
//!
//! This crate does NOT re-export any symbols. It only declares `extern "C"`
//! references to tinyasr's C API functions (which tinyasr itself defines with
//! `#[no_mangle]`). The staticlib produced here bundles tinyasr's object files,
//! so linking it into a shared library exposes all tinyasr C API symbols.
//!
//! Build:
//!   cargo build --release --target aarch64-linux-android

#![allow(dead_code, unused_variables, clippy::missing_safety_doc)]

use std::os::raw::*;

// Force cargo to link tinyasr as a dependency.
#[allow(unused_imports)]
use tinyasr::version as _;

// ---- extern "C" references to tinyasr's C API (defined in tinyasr's ffi.rs) ----

extern "C" {
    pub fn tinyasr_version() -> u32;

    pub fn tinyasr_load(
        asr: *const u8,
        asr_len: usize,
        vad: *const u8,
        vad_len: usize,
        err: *mut c_char,
        err_len: usize,
    ) -> *mut c_void;

    pub fn tinyasr_load_file(
        asr_path: *const c_char,
        vad_path: *const c_char,
        err: *mut c_char,
        err_len: usize,
    ) -> *mut c_void;

    pub fn tinyasr_free(m: *mut c_void);

    pub fn tinyasr_chunk_ms(m: *const c_void) -> u32;

    pub fn tinyasr_lang_count(m: *const c_void) -> u32;

    pub fn tinyasr_lang(m: *const c_void, i: u32) -> *const c_char;

    pub fn tinyasr_set_threads(m: *mut c_void, threads: u32);

    pub fn tinyasr_session_new(
        m: *const c_void,
        lang: *const c_char,
        beam: u32,
        low_cpu: c_int,
        err: *mut c_char,
        err_len: usize,
    ) -> *mut c_void;

    pub fn tinyasr_session_push(
        s: *mut c_void,
        pcm: *const f32,
        n: usize,
    ) -> *const c_char;

    pub fn tinyasr_session_finish(s: *mut c_void) -> *const c_char;

    pub fn tinyasr_session_lang(s: *const c_void) -> *const c_char;

    pub fn tinyasr_session_set_context(
        s: *mut c_void,
        title: *const c_char,
        description: *const c_char,
        caption: *const c_char,
        score: f64,
    );

    pub fn tinyasr_session_free(s: *mut c_void);

    pub fn tinyasr_file_new(
        m: *const c_void,
        lang: *const c_char,
        beam: u32,
        err: *mut c_char,
        err_len: usize,
    ) -> *mut c_void;

    pub fn tinyasr_file_set_context(
        f: *mut c_void,
        title: *const c_char,
        description: *const c_char,
        caption: *const c_char,
        score: f64,
    );

    pub fn tinyasr_file_push(f: *mut c_void, pcm: *const f32, n: usize);

    pub fn tinyasr_file_finish(f: *mut c_void);

    pub fn tinyasr_file_lang(f: *const c_void) -> *const c_char;

    pub fn tinyasr_file_next(f: *mut c_void) -> *const c_char;

    pub fn tinyasr_file_progress(f: *const c_void) -> f32;

    pub fn tinyasr_file_position(f: *const c_void) -> f32;

    pub fn tinyasr_file_free(f: *mut c_void);
}

extern "C" {
    pub fn tinylid_load(model: *const u8, len: usize) -> *mut c_void;

    pub fn tinylid_free(m: *mut c_void);

    pub fn tinylid_num_languages(m: *const c_void) -> u32;

    pub fn tinylid_language(m: *const c_void, i: u32) -> *const c_char;

    pub fn tinylid_predict(
        m: *const c_void,
        audio: *const f32,
        n: usize,
        sample_rate: u32,
        exact: i32,
        probs_out: *mut f32,
    ) -> i32;

    pub fn tinylid_detect(
        m: *const c_void,
        audio: *const f32,
        n: usize,
        candidates: *const c_char,
        lang_out: *mut c_char,
        lang_len: usize,
        p_out: *mut f32,
    ) -> i32;

    pub fn tinylid_set_vad(m: *mut c_void, vad: *const u8, len: usize) -> i32;
}

/// Anchor: references every C API symbol so the linker keeps them all.
/// Called nowhere; its sole purpose is to emit undefined symbol references
/// that resolve to tinyasr's definitions at final link time.
#[allow(dead_code)]
pub extern "C" fn tinyasr_anchor() {
    unsafe {
        let _ = tinyasr_version();
        let _ = tinyasr_chunk_ms(core::ptr::null());
        let _ = tinyasr_lang_count(core::ptr::null());
        let _ = tinyasr_lang(core::ptr::null(), 0);
        let _ = tinylid_num_languages(core::ptr::null());
        let _ = tinylid_language(core::ptr::null(), 0);
    }
}
