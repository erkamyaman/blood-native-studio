# Test Studio before publishing

Build the app and run the commands in the README. Use a clean project and a simulator containing only public demo data. The capture commands save the whole Studio window, including code and logs. Check screenshots before sharing.

## Native runs

Boot one iPhone simulator and one ARM64 Android emulator. Keep only one emulator online for this test. From the Studio checkout run each command in sequence.

```sh
studio="$PWD/dist/Blood Native Studio.app/Contents/MacOS/Studio"
work=$(mktemp -d)
(cd "$work" && "$BLOOD_NATIVE/standalone/plasma" create studiofocus)
"$studio" --designer-starter > "$work/studiofocus/src/main.blood"
"$studio" "$work/studiofocus" --smoke "$work/ios.png"
"$studio" "$work/studiofocus" --smoke "$work/android.png" android
```

The smoke test runs Doctor, Check, Test, Verify and Run, waits for successive frames, then exports the window. Open both images. Confirm the heading clears the status bar and the two switches are visible. Use a fresh demo name if you already have a simulator app with the same name.

1. Turn one switch off. Check the preview follows. Pause it, tap the button and resume. The count should change once.
2. In Android, make sure clicks are ignored before enabling taps. Enable them and click the button in the preview. Disconnect the emulator. The pane should stop and clear the last frame.
3. On a disposable copy of the Inbox example, run Verify. Open the regression from Problems. Correct the state, Test, and Verify again. Keep the generated file.
4. With Verify and Run on Save enabled, introduce a bad line in the editor. Save. Confirm it does not relaunch. Fix the line and save once more.
5. To test stale-file handling, change a file outside Studio, then try to save over it from Studio. The disk edit must survive.

## What CI covers

GitHub Actions builds on macOS and checks the command planner, generated screen tests, project creation, the MCP Inbox regression, preview cancellation, emulator selection and offline assistant adapters. Input tests use an isolated adb stand-in. Run the simulator steps above separately. The test suite does not contact an AI provider.

## Release boundary

Publish the portable archives. Never upload the developer build with local tool paths. Include the [MIT license](../LICENSE) and artwork notices. Exclude dist, node_modules, SDK archives, private config, user projects and machine-specific paths. A distributable macOS build still needs relocatable dependencies, signing and notarization.

## Next comparisons

- [Flutter hot reload](https://docs.flutter.dev/tools/hot-reload) preserves state across supported changes. A future Plasma experiment should tap to three, edit a label, reload and assert the count is still three.
- [Android Studio previews](https://developer.android.com/develop/ui/compose/tooling/previews) show several configurations together. Render the same screen on a narrow device and at a large text size, then check for clipped controls and missing labels.
- [Device mirroring](https://developer.android.com/studio/run/device) makes the device part of the editing loop. Measure click-to-visible-frame latency before adding gestures or keyboard input.

## Local smoke run

The same generated Focus screen ran from the macOS app on an iPhone 18 Pro simulator running iOS 27.3 and a Pixel 6 ARM64 emulator running Android 15 (API 35). Both launches passed Doctor, Check, Test and Verify. The capture harness received seven iOS frames and six Android frames before export. These counts are not frame rates.

The Android starter counter advanced from zero to one through adb, then to two using a mouse event through Studio's preview. UI Automator confirmed the value. The Inbox test blocked launch on a failed expectation and launched on iOS after a corrected save. MCP reproduced the two-tap bug in both Blood test environments, then verified the repaired app. The two AI command adapters were tested with local stand-ins only.

## Device MCP

Use Connect MCP in the sidebar to select a dedicated Android emulator with an open Plasma app. Ask for `device_screen`, then `device_tap` at a visible button. Compare the returned PNG with the first frame. Switch away and confirm a new screen request fails. Project-only settings must omit both device tools.

## Packing list walkthrough on macOS

1. Open a disposable Plasma starter and choose Design. Add a title, three tasks, a progress label and a reset button. Move Progress above the first task. Change a color, undo and redo.
2. Inspect Blood code. Use screen, confirm, save, then close and reopen the project. Design should restore the controls. Edit the source by hand and verify that Design starts blank and Cancel preserves the edit.
3. Select an available simulator by name. Run, check its name in Preview and repeat on an Android emulator. A disconnected selection should produce an error instead of switching devices.
4. On Android enable taps. Click each task once and check the count advances from zero to three. Reset should restore zero. Run Test for the generated assertions.

The walkthrough uses automated interactions with the macOS designer, a pointer overlay and shortened build times. The running previews were captured on an iPhone 18 Pro simulator and an Android emulator. The final AI segment is a separate Inbox example.

### Windows and Linux editor revisions

Run Test, switch files or edit the source before it completes, then undo. The old output should remain readable as an outdated result. Verify without a rules file runs the structural checks only and should say **Structure**.

### Upstream Blood editor compatibility

Run `sh tests/upstream-editor.sh /path/to/blood` with Blood 0.0.28 and a trusted [Blood checkout](https://github.com/anomalyco/blood/tree/04b78875cd7b6d81199fea7200745529ff98f8be). The script copies std and pkg to a temporary workspace. It exercises SharedDocument on 10,000 lines, pastes multilingual text, rejects an old Undo request, and checks that a current Undo restores the original bytes.

This is a model test. The distributed desktop editor still uses Tk for text input. The upstream UI package is separate from the release build.
