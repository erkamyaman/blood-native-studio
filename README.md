<h1 align="center">
  <picture>
    <source media="(prefers-reduced-motion: reduce) and (prefers-color-scheme: dark)" srcset="assets/logo-drip-dark.svg#still">
    <source media="(prefers-reduced-motion: reduce)" srcset="assets/logo-drip.svg#still">
    <source media="(prefers-color-scheme: dark)" srcset="assets/logo-drip-dark.svg">
    <img src="assets/logo-drip.svg" width="460" alt="Blood Native Studio">
  </picture>
</h1>

<p align="center"><b>Design a screen. Run it on iOS and Android. Turn a bug into a test.</b></p>
<p align="center"><a href="https://github.com/erkamyaman/blood-native"><b>Blood Native</b></a> · <a href="docs/studio.mp4">Build a packing list (53s)</a> · <a href="#try-it">Get started</a> · <a href="ios/">iPhone and iPad preview</a> · <a href="#ai-and-mcp">Connect your agent</a></p>
<p align="center">
<a href="https://blood-lang.org"><img src="assets/badges/blood.svg" alt="Blood 0.0.28"></a>
<a href="LICENSE"><img src="assets/badges/license.svg" alt="MIT license"></a>
<a href="#try-it"><img src="assets/badges/status.svg" alt="Early alpha"></a>
</p>

Blood Native Studio is a desktop editor for building iOS and Android apps with [Plasma](https://github.com/erkamyaman/blood-native). Blood runs the editor core and MCP server. The macOS app uses Swift to connect that core to AppKit.

## Download

The video shows the macOS development build. The Mac download is alpha 1. The Windows and Linux downloads are alpha 4.

[Mac · Apple silicon](https://github.com/erkamyaman/blood-native-studio/releases/download/v0.1.0-alpha.1/Studio-macOS-arm64.zip) · [Windows · x64](https://github.com/erkamyaman/blood-native-studio/releases/download/v0.1.0-alpha.4/Studio-Windows-x64.zip) · [Linux · x86_64 AppImage](https://github.com/erkamyaman/blood-native-studio/releases/download/v0.1.0-alpha.4/Studio-Linux-x86_64.AppImage)

**Mac** requires macOS 15 or later. Unzip and move Studio to Applications. The download includes the Plasma runtime. For the Mac alpha download, install Blood 0.0.27 in `~/.blood/bin`, Node 24, Python 3 and the platform tools below. The app is ad hoc signed and has no Apple notarization. You can also build from source.

**Windows and Linux** include the screen designer, Android emulator preview and project search. Extract the entire Windows ZIP and run `Studio.exe`. On Linux run `chmod +x Studio-Linux-x86_64.AppImage` and open it. The AppImage was tested on Ubuntu 24.04 using `--appimage-extract-and-run`. Compatibility with older distributions varies.

To check or test an existing workspace, install Blood 0.0.28 on your PATH. Verify needs Node 24 and `BLOOD_NATIVE` pointing to your Blood Native checkout. Only run projects you trust. The bundled MCP server and on-save automation currently require the Mac app.

### Customize the Windows and Linux workbench

In a source build, choose **Customize** or press **Ctrl+,**. Preview Graphite, Midnight or Ink, choose a font size and tab width, move the workspace panel to either side or hide it, and change its width. Adjust output rows, wrapping and line numbers independently. **Cancel** restores the previous layout. **Reset defaults** previews the original layout until you save.

Use **Ctrl+B** to toggle the workspace panel and **Ctrl++** or **Ctrl+-** to zoom. Preferences are local to your account and apply across projects. They live in `Blood Native Studio/workbench.json` under %APPDATA% on Windows or XDG_CONFIG_HOME (normally ~/.config) on Linux. Alpha 4 predates these settings.

### Windows and Linux quick start

1. Press **Ctrl+N** and choose a parent folder. Give your Plasma starter a lowercase name like `cabinbag`. Existing folders are never replaced.
2. Open **Design**. Start with **Blank**, add a **Section**, two **Task** controls, **Progress** and **Reset**. Select a layer, edit its caption and press Enter. Drag layers to reorder. **Blood code** shows the generated source and test. Choose **Compact** and **Text 200%** to check wrapping. The amber line marks where scrolling starts in the mockup. These approximate previews leave generated code unchanged. Check actual layout on an emulator.
3. Choose **Try screen** to interact with tasks, buttons and switches in the phone mockup. **Edit screen** resets those interactions. Choose **Use screen** to replace the editor contents after confirmation. Review and save with **Ctrl+S**. Reopen an unchanged generated screen to keep designing. Manual edits start a blank design and stay in the editor until you confirm replacement.
4. For a new starter, set `BLOOD_NATIVE` to the checkout described below. **Check** and **Test** stage the source and native package in a temporary workspace. **Verify** runs against the project itself.
5. To view a running Android emulator, install SDK platform-tools, put `adb` on PATH or set `ANDROID_HOME`, then press **Ctrl+D**. Select an emulator and choose **Preview**. This captures the whole screen, including other apps. Interact in the emulator. Use **Pause** or close the window to stop. **Save PNG** saves the full frame. Boot and install apps separately. **Logcat** reads the last 500 entries across apps on the selected emulator. Filter by severity and text or pause updates. Logs may contain private data.
6. **Ctrl+K** prepares a request with your selection or current file and the last console output. Review it and copy it to your coding agent. Studio sends nothing automatically.

[Studio guide](https://blood-native.org/guide/studio/) · [Release notes and checksums](https://github.com/erkamyaman/blood-native-studio/releases/tag/v0.1.0-alpha.4)

![Studio editing a generated Focus mode screen with an iPhone simulator preview](docs/ios.png)

![Blood Native Studio on Linux running from the packaged AppImage](docs/linux.png)

## Try it

To build the Mac app from source, use an Apple Silicon Mac with Xcode, a simulator runtime, [Blood 0.0.28](https://github.com/anomalyco/blood/releases/tag/v0.0.28), Python 3 and Node.js 24. Studio uses a local Blood Native checkout. From this repository, run the following if you don't already have that checkout.

```sh
git clone https://github.com/erkamyaman/blood-native.git ../blood-native
git -C ../blood-native checkout d40cfdca297fcbf9ca1675bc4c89c8c7d48e4b05
```

```sh
export BLOOD_NATIVE="$(cd ../blood-native && pwd)"
blood pkg fetch
./build.sh
open "dist/Blood Native Studio.app"
```

1. Choose iOS or Android in the toolbar and run **Doctor**. In the sidebar, select an installed iPhone or iPad simulator or an ARM64 Android virtual device. **Run** can start a stopped device. Auto select requires one running device for that platform.
2. Click **+**, pick a parent directory and enter a name like `firstapp`. Use lowercase letters and digits, starting with a letter. You can also open an existing Plasma starter with ⌘O.
3. Click **Run** or press ⌘R. Studio builds and launches your app, then opens the live preview. Tap More in the simulator and watch the count change in Studio.
4. Edit a label. Choose **Studio Tools → Verify and Run on Save**, then press ⌘S. A passing check triggers a rebuild and relaunch. In-memory state resets. Choose **Verify on Save** if you only want to run checks.

The preview repeatedly captures the selected simulator or emulator screen. It can show other apps on that device. Pause or close the preview before switching to private content. On iOS, interact in Simulator. On Android, select your emulator in the sidebar and optionally turn on **Enable taps** to send clicks from Studio. Gestures and typing still use the emulator.

### Navigate a project

| Task | macOS | Windows and Linux |
|---|---|---|
| Command palette | ⇧⌘P | Ctrl+Shift+P |
| Open a file by name | ⌘P | Ctrl+P |
| Find in file / replace all |  | Ctrl+F / Ctrl+H |
| Find text in project | ⇧⌘F | Ctrl+Shift+F |
| Find a declaration | ⇧⌘O | Ctrl+Shift+O |

Use the arrow keys and Return to open a result. Search includes the current buffer and reads up to 2 MB of other project files. It shows the first 200 matches. Declaration search matches source lines by prefix. It does not resolve references. On macOS, ⌘L jumps to a line and ⇧⌘Y toggles the preview.

On macOS, select a running simulator or emulator and choose **Studio Tools → Device Tools**. Save a full screen PNG, load and filter recent logs for your running app, or rotate an Android emulator. Check the screen for private content before saving. This panel works with devices you already set up in Xcode or Android Studio.

### Android setup

Install the Android SDK through Android Studio. Select Android SDK Platform 36, Build Tools 36.0.0, Platform Tools, Emulator, an ARM64 system image, NDK 27.3.13750724 and JDK 21. Create a virtual device in Device Manager. Refresh the sidebar to list installed virtual devices and running emulators. Physical phones are excluded from this list.

Studio looks under `~/Library/Android/sdk` and checks for a JDK in the Android Studio app and Homebrew. For a custom installation, export `ANDROID_HOME`, `ANDROID_NDK_HOME` and `JAVA_HOME` before running `./build.sh`. See [Plasma setup](https://github.com/erkamyaman/blood-native/tree/d40cfdca297fcbf9ca1675bc4c89c8c7d48e4b05/standalone).

![The same generated Focus screen running on an Android emulator](docs/android.png)

## Design a screen

Open `src/main.blood` in a Plasma starter on macOS and choose **Design**. Try the [walkthrough](docs/studio.mp4).

Drag a control from the palette onto the canvas. Drag layers to reorder them. A **Section** groups the controls below it until the next section. Groups are one level deep.

1. Add a title and a **Task**. Give it a name, then duplicate it for each item in your packing list.
2. Add **Progress** and move it up in the layer list. Choose **Reset** to add a button that clears every task. Use the inspector to change the label, size and color.
3. Choose **Blood code** to inspect the source. **Use screen** asks before replacing the entire editor buffer. Review it before saving. You can undo the replacement before switching files.
4. Run the app. Checking an item updates the count. The generated test exercises the checklist and reset behavior.

![Studio editing a three-item packing list](docs/designer.png)

The design canvas uses AppKit to approximate a vertical layout. Run the app to see native rendering. Studio can reopen an unchanged generated file using its final layout comment. If you edit the code manually, Design starts blank. **Sample** loads the original switch and shared counter example. Undo and redo in the designer apply to the current session.

## Find a bug before building

The [Inbox example](https://github.com/erkamyaman/blood-native/tree/d40cfdca297fcbf9ca1675bc4c89c8c7d48e4b05/packages/blood-native/tests/verify-navigation) has a deliberate bug. Open a message, go back and the title reads “Unavailable”. Try it on a disposable copy.

```sh
demo="$(mktemp -d)/inbox"
cp -R "$BLOOD_NATIVE/packages/blood-native/tests/verify-navigation" "$demo"
"dist/Blood Native Studio.app/Contents/MacOS/Studio" "$demo"
```

Click **Verify**. In this example it finds the two taps on both platforms. Click **Problems** to jump to the generated regression. Change `s.screen = 2` to `s.screen = 0` in `src/main.blood` and run **Test** and **Verify** again.

![A two-tap failure with a generated regression test](docs/verify.png)

Verify searches a bounded set of interactions in Blood's iOS and Android test environments. It checks view structure and uses `verify.json` if present. Use **Studio Tools → Create or Open Verify Rule** to describe an expected label. Inconclusive means the search ran out of room or could not reach the condition. A reproducible failure writes `src/verified_regression_tests.blood`. Keep that test. Move it to another source filename before generating a different regression. [How the verifier works](https://github.com/erkamyaman/blood-native/blob/d40cfdca297fcbf9ca1675bc4c89c8c7d48e4b05/docs/VERIFY.md).

## AI and MCP

Select code and press ⇧⌘K. Studio prepares a request with the selection or current file and the Verify summary or recent output. Review it, remove sensitive data and **Copy Request** for another client, or **Send** using an installed, signed-in Codex CLI or Claude Code. The CLI runs in a temporary directory. Your provider may charge for use. Studio shows the answer in Output and leaves edits to you.

Studio bundles a local MCP server written in Blood. Open a trusted project and click **Connect MCP** in the sidebar. Pick Codex, Claude Desktop or OpenCode v2. Start with **Project only**. Copy the settings into your client configuration. Reconnect the client. The copied settings pin one project and include absolute paths. Keep them private. Copy fresh settings when switching projects.

| Tool | Result |
| --- | --- |
| `project_info` | Saved Blood source paths and the current verification rule |
| `read_source` | One saved Blood file under src, up to 250 KB |
| `verify_ui` | Check both environments or one platform, return traces and test code in memory |
| `run_tests` | Blood test output and exit code |
| `device_screen` | Optional Android display capture with the project in front |
| `device_tap` | Optional tap in screenshot pixels, followed by another capture |

### Try a device tap

Choose an explicit Android emulator or authorized USB test device in the MCP dialog. The app must already be running. Ask your client to capture the screen, tap a safe control and compare the two frames. Here the same button advances the counter from 6 to 7.

![Two MCP captures of the Android emulator before and after one tap](docs/mcp.png)

Only use a dedicated test device. Captures include the whole display and can include notifications. The server checks the foreground package but cannot prevent an overlay or app switch during a tap. Each capture allows one tap within 30 seconds. Replace the client settings with **Project only** and restart the server to remove access. Device control has been tested on an emulator. USB hardware remains untested.

Try asking “Run verify_ui on both platforms. Show the shortest failure you found and explain which state change caused it.” The server uses standard input and output. It exposes no arbitrary shell or file editing tool. Verify and Test execute project code, so only connect trusted projects. MCP clients may forward source and results to their provider.

## Development

The [desktop model](src/desktop.blood) also builds as a standalone Blood executable. Windows and Linux use a [Python/Tk host](desktop/studio.py) for native windows, editing and process I/O. See [desktop packaging](.github/workflows/desktop.yml) for the toolchain and smoke tests. The Mac archive is built with [mac-release.sh](desktop/mac-release.sh) using the pinned checkout and the installed Blood compiler.

Blood defines the [workspace layout and toolbar](src/workspace.blood), [syntax highlighting](src/editor.blood), [project handling](src/project.blood), [screen generator](src/designer.blood), [commands](src/main.blood), [source diagnostics](src/diagnostics.blood), [assistant requests and CLI arguments](src/assistant.blood) and [Verify result parsing](src/verify.blood). The [Blood entry point](launch/start.blood) starts a Swift host that binds the workspace to AppKit, handles native text editing, runs processes and streams device frames. The host calls the compiled Blood core in process.

The [MCP server](server/main.blood) uses Blood’s MCP and stdio packages. Node.js is still needed for the Blood Native CLI and the independent MCP client tests. If upgrading from the JavaScript server, copy a fresh configuration in Studio.

Plasma produces the native apps. The development bundle stores local tool paths and is ad hoc signed. Rebuild after moving the checkout. Share source instead of the local app bundle.

```sh
blood test studio
blood test server
./tests/android.sh
./tests/tools.sh
./tests/assistant.sh
npm ci --ignore-scripts --prefix mcp
BLOOD_BIN="$(command -v blood)" npm test --prefix mcp
"dist/Blood Native Studio.app/Contents/MacOS/Studio" --roundtrip
```

[Simulator smoke tests and release checklist](docs/TESTING.md)

Studio targets Plasma starters with a single `app` package. On Mac, Check and Test copy the app's src directory and the native package into an isolated workspace. Multi-package apps, breakpoints, app signing for distribution and physical device deployment are outside this release.

## Contributing

Thanks for helping improve Studio. See the [contributor guide](CONTRIBUTING.md), [code of conduct](CODE_OF_CONDUCT.md) and [security policy](SECURITY.md).

## License

[MIT](LICENSE) © 2026 Erkam Yaman.

The [Blood Native artwork](https://github.com/erkamyaman/blood-native/tree/main/assets) uses Anton. See the [artwork license](assets/LICENSE).
