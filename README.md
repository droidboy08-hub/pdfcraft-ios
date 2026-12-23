# Laidfolio

A PDF reader for iPhone and iPad. The name on the home screen is Laidfolio. Open `PdfCraft.xcodeproj` in Xcode and run it. The Xcode project file still uses that name so the same file opens.

This is a new SwiftUI app aimed at the same job as [PdfCraft for Android](https://github.com/bearcraft-studios/pdfcraft-android). Pages, text, links, and the outline come from that project's Rust engine (`MobileSession`, through UniFFI). SwiftUI keeps the library, the Files picker, sharing, and the toolbars. PdfCraft stays the name of the upstream project.

The Swift code here is MIT. Put your own name on the copyright line in `LICENSE` before you ship.

## Open it on a Mac

Xcode runs on macOS. Copy this `pdfcraft-ios` folder to the Mac if this copy is on Linux.

1. Install Xcode 16 or newer from the Mac App Store. Open it once and let it install the extra components.
2. Install Rust from [https://rustup.rs](https://rustup.rs). The first Xcode build compiles the engine, and that step needs `cargo`.
3. Clone the engine next to this repo, or anywhere else and set `PDFCRAFT_ANDROID` to that folder. The revision the bindings were generated from is in `PdfCraft/Engine/Generated/engine.rev`.

   ```
   cd ..
   git clone https://github.com/bearcraft-studios/pdfcraft-android.git
   git -C pdfcraft-android checkout "$(cat pdfcraft-ios/PdfCraft/Engine/Generated/engine.rev)"
   ```

   Run that from inside `pdfcraft-ios`, so the clone lands beside it. `~/Work/pdfcraft-android` is found on its own too. Do not clone the engine inside this repository. Use a path without spaces.
4. Double-click `PdfCraft.xcodeproj`.
5. Select the **PdfCraft** target, open **Signing & Capabilities**, and choose your **Team**. A free Apple ID is enough to run on the simulator and on your own phone. The paid Apple Developer Program ($99/year) is what you need later to upload to the App Store.
6. The bundle id placeholder is `app.laidfolio.ios`. Change it to one you control, such as `com.yourname.laidfolio`, before you create the App Store record. The placeholder is not registered to you.
7. Pick an iPhone or iPad simulator in the toolbar and press Run. The first build is long because it compiles the Rust engine. Later builds reuse that work. The built library stays in `engine-libs/` and is not committed.

iOS 17 or newer.

## What this build does

- Open a PDF from Files, or from another app with Share or Open In.
- Recent and starred lists. The last page is remembered. Removing a recent file does not delete a PDF you picked from Files. A file that arrived through Open In is copied into the app, and deleting that row deletes the copy.
- Continuous scroll, single page, or two pages. Pinch to zoom. Tap links. Long-press a word to copy it.
- Find, table of contents, page grid, go to page.
- Night mode. It is the same inverted grey the Android app applies to the engine's pixels. The engine itself does not draw a night page.
- Share the open file.
- Locked PDFs ask for a password.
- Light and dark follow the system, except while night mode is on.

Reading defaults live in the sliders menu on the library screen. The same controls in an open document apply to that document and become the new default.

## What is not in this build

Comments, forms, signatures, editing text, organizing pages, scan, compress, combine, export, and read aloud. Those screens are still to be built. When they are, they call the engine (`execute`, with the same tool names and JSON as the Android app). They are not drawn with a second PDF library.

## App Store

The checklist is in [docs/app-store.md](docs/app-store.md). You archive from Xcode on the Mac (**Product → Archive**) and upload with the Organizer. This repository cannot sign or submit the app.

## Rust engine

Xcode runs [scripts/build-rust-engine.sh](scripts/build-rust-engine.sh) before it compiles Swift. The script builds `pdfcraft-android` as a static library for the iPhone or the simulator, merges it into `engine-libs/`, and regenerates `PdfCraft/Engine/Generated/` when the engine checkout is not the pinned revision. One `MobileSession` is shared by the process. Calls that block run off the main thread. Page numbers in the Swift calls are 0-based. Page numbers inside tool JSON are 1-based, matching the engine.
