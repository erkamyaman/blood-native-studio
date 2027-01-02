# Studio on iPhone and iPad

This is a simulator preview of the editor itself. It runs locally. Blood defines the workspace, handles layer edits and preview actions, and generates Plasma source and tests. SwiftUI renders the native controls and handles the keyboard, local storage and Files.

## Run it

Use an Apple silicon Mac with Xcode, an iOS 17.4 or newer simulator and Blood 0.0.28. From the repository root, run:

```sh
blood pkg fetch
xcrun simctl list devices booted
./ios/build.sh "$PHONE_UDID" "$IPAD_UDID"
```

Substitute the IDs of the booted simulators you want to use. With no IDs the script only builds the app.

1. In **Design**, tap a layer to change its caption, size, colour or position. Use Add layer for more controls. On a wide iPad you can move Layers to the right in Workspace settings.
2. In **Try**, tap Passport, check the progress bar, then reset the list. Switching tabs resets the preview.
3. In **Code**, edit or export the generated source. Editing by hand detaches the draft from the design. Export it before choosing Use design code. Opening a file imports a copy of up to 512 KB. Only one draft is saved locally.

Try runs the visual model. It does not compile arbitrary edits or imported files. To run the exported code, use it as src/main.blood in a Plasma starter on a development machine. Device deployment, Verify and MCP are outside this preview.

## Test

Run `blood test studio` for the shared logic. On a fresh simulator installation with the starter checklist, run `maestro --device "$PHONE_UDID" test ios/smoke.yaml`. Repeat with the tablet ID. This edits and undoes a duplicate layer. Use a disposable simulator without personal drafts.
