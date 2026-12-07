use slint::ComponentHandle;
use stash::create_app;

fn main() -> Result<(), slint::PlatformError> {
    let ui = create_app()?;
    ui.run()
}
