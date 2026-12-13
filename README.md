# NonSleep

Git conventions: [docs/contributing/git](docs/contributing/git/)

## Requirements

- macOS 13 or later
- Swift 6.1 or later (Xcode 16.4 or later)

## Build and test

```sh
swift build
swift test
```

## App bundle

```sh
scripts/build-app.sh
```

This writes an ad-hoc signed `build/NonSleep.app`.
