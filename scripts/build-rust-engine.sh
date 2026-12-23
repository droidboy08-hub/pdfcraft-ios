#!/bin/bash
# Build pdfcraft-android as an iOS static library and refresh the Swift bindings.
# Xcode runs this before compiling the app (`xcode`). A Mac can also run it by hand.
#
#   scripts/build-rust-engine.sh xcode      # PLATFORM_NAME and ARCHS come from Xcode
#   scripts/build-rust-engine.sh device     # iPhone and iPad (arm64)
#   scripts/build-rust-engine.sh sim        # Apple silicon simulator
#   scripts/build-rust-engine.sh sim-x86    # Intel simulator
#
# The engine checkout is PDFCRAFT_ANDROID, or pdfcraft-android next to this repo,
# or ~/Work/pdfcraft-android. It is not copied into this repository.
#   git clone https://github.com/bearcraft-studios/pdfcraft-android.git
# Pin recorded in PdfCraft/Engine/Generated/engine.rev. A different checkout still
# builds; the script regenerates the bindings from that checkout.

set -eo pipefail

export PATH="${HOME}/.cargo/bin:/opt/homebrew/bin:/usr/local/bin:${PATH}"
if [[ -f "${HOME}/.cargo/env" ]]; then
  # shellcheck disable=SC1091
  source "${HOME}/.cargo/env"
fi

mode="${1:-device}"
script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ios_root="${SRCROOT:-${script_dir}/..}"
gen_dir="${ios_root}/PdfCraft/Engine/Generated"
rev_file="${gen_dir}/engine.rev"

if [[ "$(uname)" != "Darwin" ]]; then
  echo "Run this on macOS. Xcode and the iOS SDK are required to link the engine." >&2
  exit 1
fi

if ! command -v rustup >/dev/null 2>&1 || ! command -v cargo >/dev/null 2>&1; then
  echo "Install Rust from https://rustup.rs, then build again." >&2
  exit 1
fi

find_engine() {
  if [[ -n "${PDFCRAFT_ANDROID:-}" && -f "${PDFCRAFT_ANDROID}/apps/pdfcraft-android/Cargo.toml" ]]; then
    echo "${PDFCRAFT_ANDROID}"
    return
  fi
  local candidate
  for candidate in \
    "${script_dir}/../pdfcraft-android" \
    "${script_dir}/../../pdfcraft-android" \
    "${HOME}/Work/pdfcraft-android"
  do
    if [[ -f "${candidate}/apps/pdfcraft-android/Cargo.toml" ]]; then
      echo "${candidate}"
      return
    fi
  done
  return 1
}

if ! root="$(find_engine)"; then
  pin="the revision in PdfCraft/Engine/Generated/engine.rev"
  if [[ -f "${rev_file}" ]]; then
    pin="$(tr -d '[:space:]' < "${rev_file}")"
  fi
  echo "Could not find the pdfcraft-android checkout." >&2
  echo "Clone it, check out ${pin}, and set PDFCRAFT_ANDROID if it does not sit next to this repo:" >&2
  echo "  git clone https://github.com/bearcraft-studios/pdfcraft-android.git" >&2
  echo "  git -C pdfcraft-android checkout ${pin}" >&2
  exit 1
fi

target_for_arch() {
  local platform="$1"
  local arch="$2"
  case "${platform}:${arch}" in
    iphoneos:arm64) echo "aarch64-apple-ios" ;;
    iphonesimulator:arm64) echo "aarch64-apple-ios-sim" ;;
    iphonesimulator:x86_64) echo "x86_64-apple-ios" ;;
    *)
      echo "No Rust target for ${platform} / ${arch}." >&2
      exit 1
      ;;
  esac
}

platform=""
arch_list=()
case "${mode}" in
  xcode)
    platform="${PLATFORM_NAME:-}"
    if [[ "${platform}" != "iphoneos" && "${platform}" != "iphonesimulator" ]]; then
      echo "Xcode did not set a usable PLATFORM_NAME (got '${platform}')." >&2
      exit 1
    fi
    # shellcheck disable=SC2206
    arch_list=(${ARCHS:-arm64})
    ;;
  device)
    platform="iphoneos"
    arch_list=(arm64)
    ;;
  sim)
    platform="iphonesimulator"
    arch_list=(arm64)
    ;;
  sim-x86)
    platform="iphonesimulator"
    arch_list=(x86_64)
    ;;
  *)
    echo "Use: $0 [xcode|device|sim|sim-x86]" >&2
    exit 1
    ;;
esac

head_rev=""
if git -C "${root}" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  head_rev="$(git -C "${root}" rev-parse HEAD)"
fi
pinned=""
if [[ -f "${rev_file}" ]]; then
  pinned="$(tr -d '[:space:]' < "${rev_file}")"
fi
if [[ -n "${pinned}" && -n "${head_rev}" && "${head_rev}" != "${pinned}" ]]; then
  echo "warning: engine checkout ${head_rev} is not the pinned revision ${pinned}." >&2
  echo "Bindings will be regenerated from this checkout." >&2
fi

engine_dirty() {
  if [[ -z "${head_rev}" ]]; then
    return 0
  fi
  if [[ -n "$(git -C "${root}" status --porcelain --untracked-files=normal)" ]]; then
    return 0
  fi
  return 1
}

refresh_bindings() {
  local host_lib="${root}/target/release/libpdfcraft_android.dylib"
  echo "Building the host library used to generate Swift bindings"
  (
    cd "${root}"
    cargo build --release --locked -p pdfcraft-android
  )
  if [[ ! -f "${host_lib}" ]]; then
    echo "The host build did not produce ${host_lib}." >&2
    exit 1
  fi
  local bind_out
  bind_out="$(mktemp -d "${TMPDIR:-/tmp}/laidfolio-bindgen.XXXXXX")"
  echo "Generating Swift bindings with pdfcraft-android-bindgen (UniFFI 0.32.2)"
  (
    cd "${root}"
    cargo run --quiet --locked -p pdfcraft-android-bindgen -- \
      generate "${host_lib}" --language swift --out-dir "${bind_out}" --no-format
  )
  local swift_src header_src map_src
  # macOS find has no -quit. head closing the pipe must not fail the script.
  set +o pipefail
  swift_src="$(find "${bind_out}" -name 'pdfcraft_android.swift' -print | head -n 1)"
  header_src="$(find "${bind_out}" -name 'pdfcraft_androidFFI.h' -print | head -n 1)"
  map_src="$(find "${bind_out}" -name 'pdfcraft_androidFFI.modulemap' -print | head -n 1)"
  set -o pipefail
  if [[ -z "${swift_src}" || -z "${header_src}" || -z "${map_src}" ]]; then
    echo "UniFFI did not write the Swift bindings, the header, and the module map." >&2
    exit 1
  fi
  mkdir -p "${gen_dir}"
  cp "${swift_src}" "${gen_dir}/pdfcraft_android.swift"
  cp "${header_src}" "${gen_dir}/pdfcraft_androidFFI.h"
  cp "${map_src}" "${gen_dir}/pdfcraft_androidFFI.modulemap"
  if [[ -n "${head_rev}" ]]; then
    printf '%s\n' "${head_rev}" > "${rev_file}"
  fi
  rm -rf "${bind_out}"
}

need_bindings=1
if [[ -f "${gen_dir}/pdfcraft_android.swift" && -n "${head_rev}" && "${head_rev}" == "${pinned}" ]] && ! engine_dirty; then
  need_bindings=0
  echo "Swift bindings match ${head_rev}. Leaving them in place."
fi
if [[ "${need_bindings}" -eq 1 ]]; then
  refresh_bindings
fi

dest="${ios_root}/engine-libs/${platform}"
mkdir -p "${dest}"
work="$(mktemp -d "${TMPDIR:-/tmp}/laidfolio-ios-lib.XXXXXX")"
flags_line=""
built_libs=()

for arch in "${arch_list[@]}"; do
  target="$(target_for_arch "${platform}" "${arch}")"
  echo "Building pdfcraft-android for ${target}"
  rustup target add "${target}"
  log="${work}/${arch}.log"
  (
    cd "${root}"
    cargo rustc --release --locked --target "${target}" -p pdfcraft-android -- \
      --crate-type staticlib --print native-static-libs
  ) 2>&1 | tee "${log}"
  rust_a="${root}/target/${target}/release/libpdfcraft_android.a"
  if [[ ! -f "${rust_a}" ]]; then
    echo "cargo did not write ${rust_a}." >&2
    exit 1
  fi
  line="$(grep -F 'native-static-libs:' "${log}" | tail -n 1 || true)"
  if [[ -n "${line}" ]]; then
    flags_line="${line}"
  fi
  # shellcheck disable=SC2206
  tokens=(${line#*native-static-libs:})
  archives=("${rust_a}")
  kept=()
  for tok in "${tokens[@]}"; do
    case "${tok}" in
      *.a | *.lib) archives+=("${tok}") ;;
      *) kept+=("${tok}") ;;
    esac
  done
  arch_out="${work}/libpdfcraft_android-${arch}.a"
  if [[ "${#archives[@]}" -eq 1 ]]; then
    cp "${rust_a}" "${arch_out}"
  else
    libtool -static -o "${arch_out}" "${archives[@]}"
  fi
  built_libs+=("${arch_out}")
  if [[ "${#kept[@]}" -gt 0 ]]; then
    printf '%s\n' "${kept[@]}" > "${work}/link.resp"
  fi
done

if [[ "${#built_libs[@]}" -eq 1 ]]; then
  cp "${built_libs[0]}" "${dest}/libpdfcraft_android.a"
else
  lipo -create "${built_libs[@]}" -output "${dest}/libpdfcraft_android.a"
fi

if [[ -f "${work}/link.resp" ]]; then
  cp "${work}/link.resp" "${dest}/link.resp"
else
  : > "${dest}/link.resp"
  echo "warning: cargo did not print native-static-libs. The Xcode target still links the usual Apple frameworks." >&2
fi
rm -rf "${work}"

echo "Static library:"
echo "  ${dest}/libpdfcraft_android.a"
if [[ -n "${flags_line}" ]]; then
  echo "${flags_line}"
fi
