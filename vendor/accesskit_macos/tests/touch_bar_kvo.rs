// Regression based on AccessKit #835.
// Copyright 2026 The AccessKit Authors. All rights reserved.
// Licensed under the Apache License, Version 2.0 (found in
// the LICENSE-APACHE file) or the MIT license (found in
// the LICENSE-MIT file), at your option.

use std::{cell::Cell, ffi::c_void, rc::Rc};

use accesskit::{ActionHandler, ActionRequest, ActivationHandler, TreeUpdate};
use accesskit_macos::SubclassingAdapter;
use objc2::rc::{Id, autoreleasepool};
use objc2::runtime::{AnyClass, AnyObject};
use objc2::{class, msg_send, msg_send_id};
use objc2_app_kit::NSView;
use objc2_foundation::{NSObject, NSPoint, NSString};

struct TrackRelease(Rc<Cell<bool>>);

impl ActivationHandler for TrackRelease {
    fn request_initial_tree(&mut self) -> Option<TreeUpdate> {
        None
    }
}

impl Drop for TrackRelease {
    fn drop(&mut self) {
        self.0.set(true);
    }
}

struct NoActions;

impl ActionHandler for NoActions {
    fn do_action(&mut self, _: ActionRequest) {}
}

fn create_adapter(view: &NSView, released: &Rc<Cell<bool>>) -> SubclassingAdapter {
    unsafe {
        SubclassingAdapter::new(
            view as *const NSView as *mut c_void,
            TrackRelease(Rc::clone(released)),
            NoActions,
        )
    }
}

fn runtime_class(view: &NSView) -> &'static AnyClass {
    let object: &AnyObject = view;
    object.class()
}

fn main() {
    autoreleasepool(|_| {
        let view: Id<NSView> = unsafe { msg_send_id![class!(NSView), new] };
        let original = runtime_class(&view);
        let plain_released = Rc::new(Cell::new(false));
        drop(create_adapter(&view, &plain_released));
        assert!(plain_released.get());
        assert!(std::ptr::eq(runtime_class(&view), original));

        let released = Rc::new(Cell::new(false));
        let adapter = create_adapter(&view, &released);
        let base = runtime_class(&view);
        let observer = NSObject::new();
        let path = NSString::from_str("nextResponder");
        let context = std::ptr::null_mut::<c_void>();
        let _: () = unsafe {
            msg_send![&*view, addObserver: &*observer, forKeyPath: &*path, options: 0usize, context: context]
        };
        let observed = runtime_class(&view);
        assert!(!std::ptr::eq(observed, base));
        drop(adapter);
        assert!(released.get());
        assert!(std::ptr::eq(runtime_class(&view), observed));
        let _: *mut AnyObject =
            unsafe { msg_send![&*view, accessibilityHitTest: NSPoint::new(0., 0.)] };
        let _: () = unsafe {
            msg_send![&*view, removeObserver: &*observer, forKeyPath: &*path, context: context]
        };
    });
    println!("AccessKit releases state and keeps AppKit's observer removable.");
}
