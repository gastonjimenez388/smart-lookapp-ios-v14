# SmartLookApp iOS MVD — pipeline validation

This is a sanitized, minimal SwiftUI app used only to validate the build path:

`private GitHub repository → GitHub Actions macOS/Xcode → unsigned .ipa → Windows/Sideloadly → iPad`

It contains no real aircraft images, embeddings, fleet data, cabin configurations, maintenance messages, credentials, or operational data.

## Local validation

The Windows workstation cannot run `xcodebuild`; the iOS build runs on the GitHub-hosted macOS runner. Push this folder to a private repository, then run **Actions → Build unsigned iOS IPA → Run workflow**.

The workflow publishes `SmartLookApp-unsigned.ipa` as an artifact. Download it only to the trusted Windows workstation, and do not commit the generated IPA.

## Sideloading boundary

Sideloadly and the iPad step are intentionally manual. Connect only the intended iPad over USB, use the user's own free Apple ID in Sideloadly, and keep the IPA local. An unsigned build may require Sideloadly's normal free-account signing step; the GitHub workflow itself never receives Apple ID credentials.

## Next step after launch validation

Once the placeholder screen launches on the iPad, port SmartLookApp Android modules one at a time, beginning with the domain models and navigation shell. Sensitive test fixtures remain local and sanitized.
