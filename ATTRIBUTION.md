# Attribution

The Swift sources in this repository are original and licensed under the MIT license in `LICENSE`. The app is named Laidfolio. That name is separate from the upstream project. The Apple PDFKit reader that was the first draft of this app has been removed. Pages are drawn by the engine described below.

PdfCraft for Android, which this app follows in purpose, is published at <https://github.com/bearcraft-studios/pdfcraft-android> under MIT OR Apache-2.0. Its PDF engine comes from <https://github.com/storytold/pdfcraft>, also MIT OR Apache-2.0. No Kotlin or Rust source from those repositories is copied here. The app links the engine as a static library that Xcode builds from a separate checkout. The MIT license does not grant the name PdfCraft.

`PdfCraft/Engine/Generated/` is produced by [UniFFI](https://github.com/mozilla/uniffi-rs) 0.32.2 from that library. UniFFI is MPL-2.0. Those generated files stay under that license. The rest of the Swift in this repository is the MIT license in `LICENSE`.

SwiftUI and the iOS SDK are Apple software and stay under Apple's terms.

This app is not affiliated with Adobe. Acrobat is a trademark of Adobe Inc.
