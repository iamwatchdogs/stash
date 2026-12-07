//! Desktop UI smoke test using Slint's headless testing backend.
//!
//! `init_no_event_loop()` installs a thread-local testing platform, so this
//! file keeps a single test to stay safe under any test-runner threading mode.

#![cfg(any(target_os = "linux", target_os = "macos", target_os = "windows"))]

use i_slint_backend_testing::init_no_event_loop;
use stash::AppWindow;

#[test]
fn app_window_smoke() {
    init_no_event_loop();

    let app = AppWindow::new().unwrap();
    assert_eq!(app.get_greeting(), "Hello, world!");

    app.set_greeting("hi".into());
    assert_eq!(app.get_greeting(), "hi");
}
