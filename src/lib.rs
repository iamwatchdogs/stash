#[allow(
    missing_debug_implementations,
    clippy::unwrap_used,
    clippy::panic,
    reason = "Slint-generated code"
)]
pub mod ui {
    slint::include_modules!();
}

pub use ui::AppWindow;

pub fn create_app() -> Result<AppWindow, slint::PlatformError> {
    AppWindow::new()
}
