# Contributing to Blood Native Studio

Thanks for trying Studio. A small project that reproduces a broken preview is as useful as a patch.

## Get running

Fork the repository and clone your fork. Follow [Try it](README.md#try-it) for the pinned Blood Native checkout, compiler and macOS build. Keep the same `BLOOD_NATIVE` setting in your test shell.

Start with a disposable Plasma starter. Edit a label, save it and reopen the project. If you change device support, follow the [simulator checklist](docs/TESTING.md) and note which targets you tried.

## Check a change

After building Studio, run these from the repository root.

```sh
blood test studio
blood test server
./tests/tools.sh
./tests/android.sh
./tests/assistant.sh
npm ci --ignore-scripts --prefix mcp
BLOOD_BIN="$(command -v blood)" npm test --prefix mcp
"dist/Blood Native Studio.app/Contents/MacOS/Studio" --roundtrip
```

## Send a patch

Describe the problem, include the smallest steps to reproduce it and add a regression test when fixing a bug. A cropped screenshot helps with UI changes. Remove personal data, device identifiers and local paths. Leave build outputs out of the PR.

Please follow our [code of conduct](CODE_OF_CONDUCT.md). Send sensitive findings through [private reporting](SECURITY.md).
