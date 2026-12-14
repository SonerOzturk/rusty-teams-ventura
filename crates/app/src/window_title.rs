//! The compact title is local to the window; the bundle and menu names stay unchanged.

use std::borrow::Cow;

use gpui_kit::{App, Global, Window};
use store::Store;

const META_COMPACT_TITLE: &str = "appearance.compact_window_title";

struct CompactTitle(bool);

impl Global for CompactTitle {}

pub fn load(store: &Store) -> bool {
    store.meta(META_COMPACT_TITLE).ok().flatten().as_deref() == Some("true")
}

fn save(store: &Store, compact: bool) -> store::Result<()> {
    store.set_meta(META_COMPACT_TITLE, if compact { "true" } else { "false" })
}

fn label(compact: bool) -> &'static str {
    if compact { "Teams" } else { app_base::APP_NAME }
}

fn title_for(compact: bool, account: Option<&str>) -> Cow<'static, str> {
    let label = label(compact);
    match account {
        Some(account) => format!("{label} ({account})").into(),
        None => label.into(),
    }
}

pub fn native_title(compact: bool) -> Cow<'static, str> {
    title_for(compact, store::account::current())
}

pub fn install(store: &Store, cx: &mut App) {
    cx.set_global(CompactTitle(load(store)));
}

pub fn current(cx: &App) -> bool {
    cx.try_global::<CompactTitle>().is_some_and(|compact| compact.0)
}

pub fn display_label(cx: &App) -> &'static str {
    label(current(cx))
}

/// Settings are shown within the main window, so `window` is the native window
/// we also update for the operating system and accessibility tree.
pub fn set_compact(
    compact: bool,
    store: &Store,
    window: &mut Window,
    cx: &mut App,
) -> store::Result<()> {
    save(store, compact)?;
    cx.set_global(CompactTitle(compact));
    window.set_window_title(&native_title(compact));
    cx.refresh_windows();
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn both_titles_preserve_the_existing_account_suffix() {
        assert_eq!(title_for(false, None), "Rusty Teams");
        assert_eq!(title_for(true, None), "Teams");
        assert_eq!(title_for(false, Some("Work")), "Rusty Teams (Work)");
        assert_eq!(title_for(true, Some("Work")), "Teams (Work)");
    }

    #[test]
    fn compact_title_is_off_by_default_and_persists_after_reopening() {
        let dir = tempfile::tempdir().unwrap();
        let path = dir.path().join("local.sqlite");
        {
            let store = Store::open(&path).unwrap();
            assert!(!load(&store));
            save(&store, true).unwrap();
        }
        {
            let store = Store::open(&path).unwrap();
            assert!(load(&store));
            save(&store, false).unwrap();
        }
        assert!(!load(&Store::open(&path).unwrap()));
    }
}
