# NonSleep

Git conventions: [docs/contributing/git](docs/contributing/git/)

## Requirements

- macOS 13 or later
- Xcode 26 or later (CI builds with Xcode 26.6)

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
