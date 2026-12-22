# Darling Foundation

*Note: GitHub says this repository is based on gnusteps/libs-base. That was true in the past but it has since been replaced with an entirely different base project (Appportable Cocotron, and some others). We are not thousands of commits behind 😆.*

## What's here

This is `Foundation.framework` for [Darling](https://github.com/darlinghq/darling).

| Path | Contents |
|---|---|
| `src`, `include` | The framework and its headers |
| `tools` | The `defaults` and `plutil` commands |
| `services` | `filecoordinationd` |
| `test`, `tests` | Tests |

## Building

This repository is built as part of Darling, where it's the `src/external/foundation` submodule. With a Swift toolchain, the framework also re-exports the Swift Foundation overlay. See the [build instructions](https://docs.darlinghq.org/build-instructions.html).

## Testing

Configure the Darling build with `-DENABLE_TESTS=ON` to build the programs in `test`. The NSXPC ones and their launchd service are installed, with the programs in `/usr/libexec`. The others stay in the build directory.

`tests` has standalone programs that run inside Darling. Some give their `clang` command in a comment at the top. Build one and run it with `darling shell`.

The `tests/*-host.sh` scripts build parts of Foundation on the host, without Darling. Each one's header comment says what it needs, such as a GNUstep-ABI Objective-C runtime.

## Contributing

See [Contributing](https://docs.darlinghq.org/contributing/index.html) for how to submit a pull request.

## License

See [LICENSE](LICENSE) (LGPL) and [THIRD-PARTY-NOTICES.md](THIRD-PARTY-NOTICES.md), which covers code adapted from other projects.

## TODO
- [ ] Remove warnings
