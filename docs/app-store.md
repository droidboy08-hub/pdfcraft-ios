# App Store checklist

Do this on a Mac after the app runs on a device and you are happy with the reader. The store text should match the reader in the README: open, scroll, zoom, links, find, outline, thumbnails, and night mode, drawn by the PdfCraft engine.

## Account and signing

1. Enroll in the [Apple Developer Program](https://developer.apple.com/programs/) ($99/year). A free Apple ID cannot upload a build.
2. In Xcode, set the PdfCraft target's Team to that account. The target name in Xcode is still PdfCraft. The name on the phone is Laidfolio.
3. Set the bundle id to a reverse-DNS id you own. The project placeholder is `app.laidfolio.ios`, and it is not registered to you. Create the same id under Certificates, Identifiers & Profiles if Xcode does not create it for you.
4. Leave the export-compliance answer as it is. `Info.plist` sets `ITSAppUsesNonExemptEncryption` to false. The app does not add its own encryption. A password-protected PDF is opened by the engine with the password the reader types.

## Listing

Create the app in App Store Connect. You will need:

- Name: Laidfolio. Apple still decides whether that name is available when you create the record. PdfCraft is the upstream project's name, and the MIT license does not grant it.
- Subtitle: PDF reader, on your iPhone. Description and keywords should describe a PDF reader. Do not use Adobe or Acrobat.
- A privacy policy URL and a support URL on a site you control. The app does not collect data. Say that files stay on the device and there is no account.
- Screenshots of the sizes App Store Connect marks as required. Capture them from the Simulator: the library, an open document, find, and the contents list. Include an iPad if the target still supports iPad (`TARGETED_DEVICE_FAMILY` is iPhone and iPad).
- Age rating. This reader has no restricted content of its own.
- Copyright line with your name.
- Category: Productivity.
- Price: free, unless you add a purchase later.
- App Privacy: Data Not Collected. The privacy manifest is `PdfCraft/PrivacyInfo.xcprivacy`. UserDefaults is declared because the app stores night mode and layout there (`CA92.1`, app functionality).

## Upload

1. Set the scheme to Any iOS Device (arm64), not a simulator.
2. Product → Archive.
3. In the Organizer, Distribute App → App Store Connect → Upload.
4. In App Store Connect, attach the build, fill review notes (offline PDF reader, no login; offer a sample PDF), and submit.

Review usually takes from a day to a few days. If they reject it, the message in Resolution Center says what to change.

## Before you call it the full Android app

Leave comments, forms, signatures, editing, organize, scan, compress, export, and read aloud out of the description until those screens exist. They will call the same engine tools as the Android app. The listing should describe the reader this build actually ships.
