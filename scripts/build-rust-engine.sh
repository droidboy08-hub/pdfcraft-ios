#!/bin/bash
# Build the PdfCraft Android Rust crate as an iOS static library.
# The Xcode app does not link this output. It reads PDFs with PDFKit until
# UniFFI Swift bindings replace that path.
#
# Usage, on macOS, from anywhere:
#   scripts/build-rust-engine.sh            # iPhone / iPad device (arm64)
#   scripts/build-rust-engine.sh sim        # Apple silicon simulator
#
# The Android checkout is PDFCRAFT_ANDROID, or ../pdfcraft-android next to
# this repo, or ~/Work/pdfcraft-android. Clone it yourself:
#   git clone https://github.com/bearcraft-studios/pdfcraft-android.git

set -euo pipefail

if [[ "$(uname)" != "Darwin" ]]; then
  echo "Run this on macOS. The iOS SDK is not on this machine." >&2
  exit 1
fi

mode="${1:-device}"
case "$mode" in
  device) target="aarch64-apple-ios" ;;
  sim) target="aarch64-apple-ios-sim" ;;
  *)
    echo "Use: $0 [device|sim]" >&2
    exit 1
    ;;
esac

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="${PDFCRAFT_ANDROID:-}"
if [[ -z "$root" ]]; then
  for candidate in \
    "$script_dir/../pdfcraft-android" \
    "$script_dir/../../pdfcraft-android" \
    "$HOME/Work/pdfcraft-android"
  do
    if [[ -f "$candidate/apps/pdfcraft-android/Cargo.toml" ]]; then
      root="$candidate"
      break
    fi
  done
fi

if [[ -z "$root" || ! -f "$root/apps/pdfcraft-android/Cargo.toml" ]]; then
  echo "Could not find the pdfcraft-android checkout." >&2
  echo "Clone https://github.com/bearcraft-studios/pdfcraft-android and set PDFCRAFT_ANDROID." >&2
  exit 1
fi

if ! command -v rustup >/dev/null 2>&1 || ! command -v cargo >/dev/null 2>&1; then
  echo "Install Rust from https://rustup.rs and run this again." >&2
  exit 1
fi

rustup target add "$target"
echo "Building pdfcraft-android for $target"
echo "The first build compiles the whole engine. Later builds are incremental."
(
  cd "$root"
  cargo rustc --release --target "$target" -p pdfcraft-android -- --crate-type staticlib
)

lib="$root/target/$target/release/libpdfcraft_android.a"
echo
echo "Static library:"
echo "  $lib"
out="$script_dir/../bindings"
echo
echo "The Android crate is a cdylib plus an rlib. This command asks rustc for a staticlib"
echo "for this one build. That repo pins UniFFI 0.32.2 and ships the generator as"
echo "pdfcraft-android-bindgen. From the Android checkout:"
echo "  cargo run -p pdfcraft-android-bindgen --bin uniffi-bindgen -- generate --library \"$lib\" --language swift --out-dir \"$out\""
echo "If generate rejects --out-dir, run the same binary with --help and use the output flag it prints."
echo
echo "If cargo fails on an iOS-only dependency, the Xcode app still builds with PDFKit."
echo "Linking the generated bindings into the app is a separate change."
