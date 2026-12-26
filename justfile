# Canonical task entrypoint for AI coding agents

# Isolated target dir for opt-in Forge recipes so Forge never ping-pongs
# artifacts with plain `cargo`, `rust-analyzer`, `prek`, or `cargo llvm-cov`.
forge_target := "target/forge"

default:
  @just --list

fmt:
  cargo fmt --all

check:
  cargo fmt --check
  cargo clippy --all-targets --all-features -- -D warnings

test:
  cargo nextest run || cargo test
  @if [ -f src/lib.rs ] || rg -q '^\[workspace\]|^\[lib\]' Cargo.toml; then cargo test --doc; fi

cov:
  cargo llvm-cov --all-features --workspace

audit:
  cargo deny check
  cargo audit
  cargo machete

# Opt-in local dev/worktree recipes using Forge (keeps cargo canonical for CI,
# release qualification, coverage, `cargo audit` + deny.toml, and non-arm64 hosts).

# Check local Forge installation, toolchain match, and store health
forge-doctor:
  forge doctor

forge-build *args:
  CARGO_TARGET_DIR={{forge_target}} FORGE_OFFLINE=1 forge build {{args}}

forge-run *args:
  CARGO_TARGET_DIR={{forge_target}} FORGE_OFFLINE=1 forge run {{args}}

forge-test *args:
  CARGO_TARGET_DIR={{forge_target}} FORGE_OFFLINE=1 forge test --fast {{args}}
  @if [ -f src/lib.rs ] || rg -q '^\[workspace\]|^\[lib\]' Cargo.toml; then CARGO_TARGET_DIR={{forge_target}} FORGE_OFFLINE=1 forge test --doc; fi

forge-du:
  forge du {{forge_target}}
