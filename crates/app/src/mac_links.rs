//! Native macOS open-URL events use the same prejoin flow as a pasted meeting link.

fn normalize(raw: &str) -> Option<String> {
    if raw.len() > 16_384 || raw.chars().any(char::is_control) {
        return None;
    }
    let raw = raw.trim();
    let url = if let Some(rest) = raw.strip_prefix("msteams://") {
        format!("https://{rest}")
    } else if let Some(rest) = raw.strip_prefix("msteams:/") {
        format!("https://teams.microsoft.com/{rest}")
    } else if raw.starts_with("https://") {
        raw.to_owned()
    } else {
        return None;
    };
    // Restrict the authority before passing the URL to the existing meeting parser.
    // Do not allow credentials, ports, backslashes or lookalike hosts.
    let authority = url.strip_prefix("https://")?.split(['/', '?', '#']).next()?;
    if !matches!(authority, "teams.microsoft.com" | "teams.cloud.microsoft" | "teams.live.com")
        || url.contains('\\')
    {
        return None;
    }
    teams_core::parse_meeting_link(&url)?;
    Some(url)
}

#[cfg(target_os = "macos")]
pub(crate) use native::{make_default, receive, start};

#[cfg(target_os = "macos")]
mod native {
    use gpui_kit::*;
    use objc2::{class, msg_send};
    use objc2::runtime::AnyObject;
    use std::sync::Mutex;
    use std::sync::atomic::{AtomicBool, Ordering};
    use std::time::Duration;

    // GPUI's callback can run before the app state exists or while AppKit is
    // handling another update. Keep only the most recent meeting intent.
    static PENDING: Mutex<Option<String>> = Mutex::new(None);
    static ACTIVATE: AtomicBool = AtomicBool::new(false);
    static UNSUPPORTED: AtomicBool = AtomicBool::new(false);

    pub(crate) fn receive(urls: Vec<String>) {
        if let Some(url) = urls.iter().rev().find_map(|url| super::normalize(url)) {
            *PENDING.lock().unwrap() = Some(url);
            ACTIVATE.store(true, Ordering::Release);
        } else {
            UNSUPPORTED.store(true, Ordering::Release);
        }
    }

    pub(crate) fn start(cx: &mut App) {
        let Some(handle) = cx.try_global::<crate::app_state::AppHandle>() else {
            return;
        };
        let state = handle.0.clone();
        cx.spawn(async move |cx| {
            loop {
                let _ = cx.update(|cx| {
                    // Bring the app forward even if authentication is still pending.
                    // Leave the link queued until calls can resolve meeting IDs.
                    if UNSUPPORTED.swap(false, Ordering::AcqRel) {
                        crate::main_window::show(cx);
                        state.update(cx, |state, cx| {
                            state.raise_notice(crate::i18n::tr("settings.general.unsupported_teams_link"), None, cx);
                        });
                    }
                    if PENDING.lock().unwrap().is_none() {
                        return;
                    }
                    if ACTIVATE.swap(false, Ordering::AcqRel) {
                        crate::main_window::show(cx);
                        cx.activate(true);
                    }
                    let ready = {
                        let state = state.read(cx);
                        state.mode.demo || (state.connection == crate::backend::ConnectionState::Online
                            && state.call_launcher.is_some())
                    };
                    if ready {
                        let link = PENDING.lock().unwrap().take();
                        if let Some(link) = link {
                            state.update(cx, |state, cx| state.join_meeting_link(&link, cx));
                        }
                    }
                });
                cx.background_executor().timer(Duration::from_millis(300)).await;
            }
        }).detach();
    }

    #[link(name = "CoreServices", kind = "framework")]
    unsafe extern "C" {
        fn LSSetDefaultHandlerForURLScheme(scheme: *const AnyObject, bundle: *const AnyObject) -> i32;
        fn LSCopyDefaultHandlerForURLScheme(scheme: *const AnyObject) -> *mut AnyObject;
    }
    #[link(name = "CoreFoundation", kind = "framework")]
    unsafe extern "C" {
        fn CFRelease(value: *const AnyObject);
    }

    pub(crate) fn make_default() -> bool {
        // Foundation NSString and CFStringRef are toll-free bridged.
        unsafe {
            let bundle: *mut AnyObject = msg_send![class!(NSBundle), mainBundle];
            let identifier: *mut AnyObject = msg_send![bundle, bundleIdentifier];
            if identifier.is_null() {
                return false;
            }
            let scheme: *mut AnyObject = msg_send![class!(NSString), stringWithUTF8String: c"msteams".as_ptr()];
            if LSSetDefaultHandlerForURLScheme(scheme, identifier) != 0 {
                return false;
            }
            let current = LSCopyDefaultHandlerForURLScheme(scheme);
            if current.is_null() {
                return false;
            }
            let matches: bool = msg_send![identifier, isEqualToString: current];
            CFRelease(current);
            matches
        }
    }
}

#[cfg(test)]
mod tests {
    use super::normalize;

    #[test]
    fn meeting_links_keep_the_query() {
        let web = "https://teams.microsoft.com/meet/123456789012?p=AbC12";
        assert_eq!(normalize(web).as_deref(), Some(web));
        assert_eq!(normalize("msteams://teams.microsoft.com/meet/123456789012?p=AbC12").as_deref(), Some(web));
        assert_eq!(normalize("msteams:/meet/123456789012?p=AbC12").as_deref(), Some(web));
        let thread = "https://teams.microsoft.com/l/meetup-join/19%3ameeting_demo%40thread.v2/0?context=%7b%22Tid%22%3a%22tenant-1%22%2c%22Oid%22%3a%22organizer-1%22%7d";
        assert_eq!(normalize(&thread.replacen("https:", "msteams:", 1)).as_deref(), Some(thread));
        assert!(normalize("msteams://teams.cloud.microsoft/meet/123?p=x").is_some());
    }

    #[test]
    fn rejects_other_urls_and_spoofed_authorities() {
        for raw in [
            "https://example.com/meet/123",
            "msteams://teams.microsoft.com.evil.test/meet/123",
            "msteams://teams.microsoft.com@evil.test/meet/123",
            "msteams://evil.test@teams.microsoft.com/meet/123",
            "https://teams.microsoft.com:443/meet/123",
            "https://teams.microsoft.com/l/chat/0/0",
            "https://teams.microsoft.com/meet/",
            "http://teams.microsoft.com/meet/123",
            "msteams://teams.microsoft.com/meet/123\n",
        ] {
            assert!(normalize(raw).is_none(), "{raw}");
        }
    }
}
