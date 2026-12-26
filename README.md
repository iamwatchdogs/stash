# Stash

Stash is a personal desktop app for notes, code snippets, and secrets. Use Stash to find, read, copy, and edit your items offline. The app makes no network requests.

The vault starts locked. Notes and snippets stay available when the vault is locked. Secrets stay hidden until you unlock the vault with a 4-digit PIN. Stash runs on macOS, Windows, and Linux.

> [!IMPORTANT]
> This repo is still a basic project scaffold. It does not have a working app yet.
> More details are in the `docs` directory. Start with [REQUIREMENTS.md](docs/REQUIREMENTS.md).

## Tech stack

- Rust 2024 (1.100.1)
- [Slint UI](https://github.com/slint-ui/slint) 1.19
- SQLite with FTS5 (planned)
- rusqlite (planned)
- [Forge](https://github.com/0xtlt/forge)
- `just`
- [prek](https://github.com/j178/prek)
- [ohmyrust](https://github.com/agnogad/ohmyrust): repo scaffold

Rust gives fast start, low memory use, and one small native binary for each OS. Slint builds a native desktop UI without a webview or Electron. SQLite keeps all data in one local file. WAL mode and FTS5 keep reads fast and writes safe. `rusqlite` will connect Rust to SQLite. Those crates are not added yet.

This repo was scaffolded with ohmyrust. It sets the lint and check rules. Forge gives fast local builds with a shared crate cache. `just` runs the common format, check, test, and audit commands. `prek` checks commits and pushes. Cargo and LLVM stay the standard path for CI and releases.

## Set up the repo

1. Install Rust with [rustup](https://rustup.rs/). Rustup reads `rust-toolchain.toml` and installs Rust 1.100.1 with `rustfmt` and `clippy`.
2. Install Forge. See the [Forge install guide](https://github.com/0xtlt/forge#install). Run `forge doctor` to check the setup.
3. Install `just`. On macOS, run `brew install just`. On other systems, see the [just installation guide](https://github.com/casey/just#installation).
4. Clone the repo and change to the `stash` directory:

```sh
git clone <repo-url>
cd stash
```

5. Build and run the app with Forge:

```sh
just forge-run
```

6. Run the common checks:

```sh
just fmt
just check
just forge-test
```

7. Optional. Install the git hooks with `prek`:

```sh
uv tool install prek
prek install
```

### More Forge commands

`justfile` has Forge recipes. They write to `target/forge` and set `FORGE_OFFLINE=1`. Run `just forge-doctor` to check the local Forge setup.

```sh
just forge-doctor
just forge-build
just forge-run
just forge-test
just forge-du
```

Cargo and LLVM stay canonical for CI, release qualification, coverage, `cargo audit`, and `deny.toml`. Forge is experimental on native Windows x64 and needs `FORGE_EXPERIMENTAL_WINDOWS=1`.

> [!WARNING]
> Stash is a Slint UI Rust project. This repo uses [Forge by 0xtlt](https://github.com/0xtlt/forge) by default for local builds. Forge has no official prebuild for **Windows ARM64** or **macOS x86** ([Forge install](https://github.com/0xtlt/forge#install), [lab evidence](docs/database/evidence.md)). Skip the Forge steps above on those platforms. Use these Cargo and LLVM commands in the same order instead:
>
> ```sh
> rustup show       # checks the local toolchain.
> cargo build
> cargo run
> cargo test
> du -sh target     # shows the build disk use
> ```


## License

MIT License. See [LICENSE](LICENSE) for the full text.

Copyright (c) 2026 Shamith Nakka.
