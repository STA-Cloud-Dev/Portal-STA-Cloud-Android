mod navigation;

use tauri::{WebviewUrl, WebviewWindowBuilder};
use tauri_plugin_opener::OpenerExt;

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() {
    tauri::Builder::default()
        .plugin(tauri_plugin_opener::init())
        .setup(|app| {
            let handle = app.handle().clone();
            WebviewWindowBuilder::new(
                app,
                "main",
                WebviewUrl::External(navigation::PORTAL_URL.parse()?),
            )
            .title("Portal STA Cloud")
            .on_navigation(move |url| match navigation::classify(url) {
                navigation::Destination::Portal => true,
                navigation::Destination::External => {
                    // No remote page receives IPC permissions. Only this native
                    // navigation callback may ask the OS to open an external URL.
                    if let Err(error) = handle.opener().open_url(url.as_str(), None::<&str>) {
                        eprintln!("Could not open external application: {error}");
                    }
                    false
                }
                navigation::Destination::Blocked => false,
            })
            .build()?;
            Ok(())
        })
        .run(tauri::generate_context!())
        .expect("Portal STA Cloud could not start");
}
