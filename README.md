# Laidfolio

A PDF reader for iPhone and iPad. The name on the home screen is Laidfolio. Open `PdfCraft.xcodeproj` in Xcode and run it. The Xcode project file still uses that name so the same file opens.

This is a new SwiftUI app aimed at the same job as [PdfCraft for Android](https://github.com/bearcraft-studios/pdfcraft-android). The Android app draws pages with a Rust engine and a Kotlin interface. This target draws pages with Apple PDFKit, so it builds in Xcode without Rust. The Rust library is not linked yet. See [the engine script](scripts/build-rust-engine.sh) when you want that work to start. PdfCraft stays the name of the upstream project.

The Swift code here is MIT. Put your own name on the copyright line in `LICENSE` before you ship.

## Open it on a Mac

Xcode runs on macOS. Copy this `pdfcraft-ios` folder to the Mac if this copy is on Linux.

1. Install Xcode 16 or newer from the Mac App Store. Open it once and let it install the extra components.
2. Double-click `PdfCraft.xcodeproj`.
3. Select the **PdfCraft** target, open **Signing & Capabilities**, and choose your **Team**. A free Apple ID is enough to run on the simulator and on your own phone. The paid Apple Developer Program ($99/year) is what you need later to upload to the App Store.
4. The bundle id placeholder is `app.laidfolio.ios`. Change it to one you control, such as `com.yourname.laidfolio`, before you create the App Store record. The placeholder is not registered to you.
5. Pick an iPhone or iPad simulator in the toolbar and press Run.

iOS 17 or newer.

## What this build does

- Open a PDF from Files, or from another app with Share or Open In.
- Recent and starred lists. The last page is remembered. Removing a recent file does not delete a PDF you picked from Files. A file that arrived through Open In is copied into the app, and deleting that row deletes the copy.
- Continuous scroll, single page, or two pages. Pinch to zoom. Tap links. Select text with the system menu.
- Find, table of contents, page grid, go to page.
- Night mode. It inverts the page, including photos.
- Share the open file.
- Locked PDFs ask for a password.
- Light and dark follow the system, except while night mode is on.

Reading defaults live in the sliders menu on the library screen. The same controls in an open document apply to that document and become the new default.

## What is not in this build

Comments, forms, signatures, editing, page tools, scan, compress, combine, export, and read aloud. Those exist in the Android app and depend on its Rust engine.

## App Store

The checklist is in [docs/app-store.md](docs/app-store.md). You archive from Xcode on the Mac (**Product → Archive**) and upload with the Organizer. This repository cannot sign or submit the app.

## Rust engine, later

The Android crate `pdfcraft-android` exposes `MobileSession` through UniFFI. `scripts/build-rust-engine.sh` builds that crate as an iOS static library on macOS. Wiring the generated Swift bindings in place of PDFKit is a later change. The Xcode target does not run that script.
