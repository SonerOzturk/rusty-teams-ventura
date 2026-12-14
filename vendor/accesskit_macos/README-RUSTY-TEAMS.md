# AccessKit macOS backport

This is `accesskit_macos` 0.26.3 from crates.io, with the runtime change from
[AccessKit #835](https://github.com/AccessKit/accesskit/pull/835) (commit
`64e9a47ddaac64c9082214f472fa6fcafbc86430`) applied to `src/subclass.rs`.
GPUI 0.3.8 expects the 0.24 AccessKit tree types, so the workspace cannot use
the upstream 0.27.2 adapter with its newer tree types without a coordinated
GPUI update. This patch preserves AppKit's key-value observer subclass while
still releasing the accessibility adapter on close. Do not remove accessibility
support or substitute a blanket Objective-C exception trap.

Main-thread regression test, on macOS:
```sh
cargo test --manifest-path vendor/accesskit_macos/Cargo.toml --test touch_bar_kvo
```

Then try `--demo` on an Intel Mac. Close a window with the red button,
reopen it, try Command-W and Command-Q, and check VoiceOver still works.
