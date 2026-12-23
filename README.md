# Laidfolio

A PDF reader for iPhone and iPad. The name on the home screen is Laidfolio. Open `PdfCraft.xcodeproj` in Xcode and run the **PdfCraft** target. That project name stays so the same file still opens.

Pages, text, links, find, and the outline come from the [PdfCraft](https://github.com/storytold/pdfcraft) Rust engine, through the same `MobileSession` API as [PdfCraft for Android](https://github.com/bearcraft-studios/pdfcraft-android). SwiftUI is the library, the Files picker, sharing, the password sheet, and the toolbars. The Apple PDFKit reader that used to be in this repo has been removed.

The Swift code here is MIT. Put your own name on the copyright line in `LICENSE` before you ship. The generated UniFFI bindings stay under MPL-2.0. See [ATTRIBUTION.md](ATTRIBUTION.md).

## Open it on a Mac

Xcode runs on macOS. This repository cannot compile or sign the app.

1. Install Xcode 16 or newer from the Mac App Store. Open it once and let it install the extra components.
2. Install Rust from [https://rustup.rs](https://rustup.rs). The first Xcode build compiles the engine, and that step needs `cargo`.
3. Clone the engine beside this repo, at the revision in `PdfCraft/Engine/Generated/engine.rev`. From inside `pdfcraft-ios`:

   ```
   cd ..
   git clone https://github.com/bearcraft-studios/pdfcraft-android.git
   git -C pdfcraft-android checkout "$(cat pdfcraft-ios/PdfCraft/Engine/Generated/engine.rev)"
   ```

   `~/Work/pdfcraft-android` is found on its own. For any other folder, set `PDFCRAFT_ANDROID` to that path. Keep the engine out of this repository, and use a path without spaces.
4. Double-click `PdfCraft.xcodeproj`.
5. Select the **PdfCraft** target, open **Signing & Capabilities**, and choose your **Team**. A free Apple ID is enough to run on the simulator and on your own phone. The paid Apple Developer Program ($99/year) is what you need later to upload to the App Store.
6. The bundle id placeholder is `app.laidfolio.ios`. Change it to one you control, such as `com.yourname.laidfolio`, before you create the App Store record. The placeholder is not registered to you.
7. Pick an iPhone or iPad simulator in the toolbar and press Run. iOS 17 or newer. The first build compiles the Rust engine and takes a while. Later builds reuse that work. The built library stays in `engine-libs/` and is not committed.

## What this build does

- Open a PDF from Files, or from another app with Share or Open In.
- Recent and starred lists. The last page is remembered. Removing a recent file does not delete a PDF you picked from Files. A file that arrived through Open In is copied into the app, and deleting that row deletes the copy.
- Continuous scroll, single page, or two pages. Pinch to zoom. Tap links. Long-press a word to copy it.
- Find, table of contents, page grid, go to page.
- Night mode. The engine draws the page, and the app turns each pixel into the same inverted grey the Android app uses. The engine does not draw a separate night page.
- Share the open file.
- Locked PDFs ask for a password.
- Light and dark follow the system, except while night mode is on.

Reading defaults live in the sliders menu on the library screen. The same controls in an open document apply to that document and become the new default.

## Still to build

These screens are not in the app yet. When they are added, they call the engine (`execute`, with the same tool names and JSON as the Android app):

- Comments, forms, and signatures
- Editing text and images
- Organizing pages, crop, combine, and compress
- Scan and OCR
- Export to Word, RTF, Excel, PowerPoint, JPEG, and PNG
- Read aloud, using the iOS voice on the engine's reading blocks

## How the engine is linked

Xcode runs [scripts/build-rust-engine.sh](scripts/build-rust-engine.sh) before it compiles Swift. The script builds `pdfcraft-android` as a static library for the iPhone or the simulator and links that library into the app. If the engine checkout is not the pinned revision, the script regenerates `PdfCraft/Engine/Generated/`.

One `MobileSession` is shared by the process. Calls that block run off the main thread. Page numbers in the Swift calls are 0-based. Page numbers inside tool JSON are 1-based, matching the engine.

## App Store

The checklist is in [docs/app-store.md](docs/app-store.md). Archive from Xcode on the Mac (**Product → Archive**) and upload with the Organizer. Describe the listing as the reader above. Apple still decides whether the name Laidfolio is available. Do not use Adobe or Acrobat.
