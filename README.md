# Blood Native Studio

A small macOS editor for Blood Native Plasma apps. Create a project, edit a Blood file, run its tests and launch it on a booted iPhone simulator. Click Snapshot to bring the current simulator screen alongside your code. Click again to refresh it.

The Blood core chooses the executable and arguments for each action. A Swift/AppKit host handles the window, source editor, project files, process output and simulator snapshots. The Plasma CLI builds the app. Studio has no WebView or embedded JavaScript editor.

## Build locally

Use an Apple Silicon Mac with Xcode, Blood 0.0.27, Node.js and a Blood Native checkout containing standalone/plasma. The initial test used Blood Native revision de33a32.

```sh
export BLOOD_NATIVE="$HOME/Developer/blood-native"
./build.sh
open "dist/Blood Native Studio.app"
```

The app remembers local tool paths at build time. Rebuild it if you move the tools. Share the source instead of distributing this local app bundle.

## First run

1. Boot one iPhone simulator in Xcode.
2. Click New, choose a parent folder and enter a lowercase name such as `pulse`. You can also open an existing Plasma app with ⌘O.
3. Run Doctor. Choose a file in the sidebar, edit and save with ⌘S. Run with ⌘R.
4. Interact with the app in Simulator and click Snapshot. This captures the visible screen of the booted simulator, including any other app you switched to.

Check and Test use a temporary workspace with the app's src folder and the native package. These actions assume the standard Plasma starter structure and package name `app`. Verify runs `blood-native verify --structure` against the project. Build and Run use the selected Plasma target. Commands save the current file first. Only open trusted projects.

## Tests

```sh
blood test studio
"dist/Blood Native Studio.app/Contents/MacOS/Studio" --roundtrip
```

The round trip creates a temporary project, saves an edit, reopens it and checks that a conflicting disk edit survives. For an end-to-end run, boot a single iPhone simulator and use a disposable project. This installs and launches the sample on the simulator and saves a window capture.

```sh
studio="$PWD/dist/Blood Native Studio.app/Contents/MacOS/Studio"
demo="$(mktemp -d)"
(cd "$demo" && "$BLOOD_NATIVE/standalone/plasma" create studiopulse)
"$studio" "$demo/studiopulse" --smoke "$demo/studio.png"
```

## Limits

This is a local prototype. Android actions require the Plasma Android SDK, NDK and Java setup visible to the launching process. Android device deployment is unverified. Snapshots are iOS only. Output is a task log. Debugging, interactive shell sessions, language server integration and multi-package workspaces are outside this first build.
