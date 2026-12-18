# Bernard

A personal iPhone assistant for editing selected text, asking about your screen and having voice conversations. Run the server on your own always-on Mac. The app starts in offline demo mode.

| Computer | What to do |
| --- | --- |
| Always-on Mac | [Copy the server setup prompt](Mac/README.md) or run `./Mac/install.command`. No Xcode required. |
| Mac with Xcode | Open `Bernard.xcodeproj`, sign the app and install on your iPhone. |
| iPhone | Pair in Bernard → Settings, then configure your [writing action](Writing.md), [Action Button](#action-button) and [voice trigger](Voice.md). |

For a temporary server on the MacBook running Xcode, use [same-Wi-Fi pairing](Mac/README.md#temporary-wi-fi-server) instead of installing the login agent.

## Try Live

- Pair with a live Mac server. Tap **Live** to start with the microphone off, or **Talk** to use voice. Type and speak in the same five-minute conversation. Tap the microphone to switch. Typed questions get quiet replies.
- Write a draft on the home screen, then tap **Live → Use my draft**. Adjust the request, send it and review the suggestion. **Continue** opens the revised text in Bernard with Undo. The existing selection menu, writing actions, Share extension and Shortcuts still work.
- Try “Find bakeries in Lisbon in Maps” or “Draft a message saying I’ll be ten minutes late.” Review the search term or message first. Maps and web searches open a destination after approval. Messages lets you choose the recipient and send. Bernard never sends it for you.
- Tap **Screen**, approve iOS sharing and start **Live**. Choose **Watch 30s**, confirm, then switch to another app. Come back to Bernard and ask “What happened in the app I just showed you?” Check the frame count. With no frames, try again on a supported screen. The [voice and screen guide](Voice.md) covers privacy and stopping.

### Optional developer phone controls

In Xcode, sign **PhoneControls** with the same team as Bernard. Select **Bernard Control**, select a connected developer iPhone and press **⌘U**. Keep the Xcode test running. Try **Try opening Settings → Continue** first. Then try “Open Calendar,” “Scroll down in Safari,” “Find Bluetooth in Settings,” or “Calculate 25 times 12.” The app shows one proposal at a time. Return to Bernard to approve it. Stop the test in Xcode to end the session early.

The runner uses [Apple’s UI testing framework](https://developer.apple.com/documentation/xcuiautomation) for up to five minutes. It checks Bernard’s own confirmation control while Bernard is in front. Each approved request expires after eight seconds. It opens only the listed system apps, scrolls once, enters a Settings search, or taps basic Calculator keys. Calculator clears the current expression. Use English labels for Calculator and the main Settings screen for search. UI differences, missing apps, permissions and changed layouts can stop the test. Xcode can collect test diagnostics, so use non-sensitive examples. This is experimental and requires a separate development profile. Ordinary launches have no runner. There is no general remote-control service, arbitrary tap tool or automatic sending.

## Install on iPhone

1. Use Xcode 27 with the iOS 27 SDK. The app targets iPhone on iOS 18 or newer. Full display sharing requires a supported physical iPhone running iOS 27+. Open the included project and let Swift Package Manager resolve WebRTC. XcodeGen is optional.
2. In Xcode → Settings → Apple Accounts sign in. Connect the unlocked iPhone to this Mac, trust it if prompted, and enable Developer Mode in Settings → Privacy & Security. Select the **Bernard** scheme and your iPhone as the destination.
3. In the blue project’s **Build Settings**, select the project and search for **BERNARD_ID** under All. If the ID is taken, choose a unique reverse-domain value. The writing and controls extension IDs and **BERNARD_GROUP** derive from it.
4. Under **Signing & Capabilities**, select the same team and automatic signing for **Bernard**, **BernardWriting** and **BernardControls**. Register or select the same App Group `group.<BERNARD_ID>` for Bernard and BernardWriting. The app uses that group for [shared Keychain access](https://developer.apple.com/documentation/security/sharing-access-to-keychain-items-among-a-collection-of-apps). The controls target needs no shared storage. Keep Background Modes for audio and screen capture in the app. Check [Apple’s capabilities table](https://developer.apple.com/help/account/reference/supported-capabilities-ios/) if provisioning fails.
5. Press **⌘R**. Follow iPhone trust prompts. Development installs may need periodic re-signing. TestFlight or App Store distribution needs a paid developer membership. Keep personal signing changes out of public commits.
6. Try typing `teh  test`, select it and choose **Bernard → Proofread**. Demo mode should suggest **The test**. Review before replacing. See [server pairing](Mac/README.md) for live API access.

## Writing in other apps

Select text → **Share → Bernard**. Pick Proofread, Rewrite or another tool. Review the result and use **Copy & Close**, then paste if the host did not accept the returned text. Pin Bernard in the share sheet for faster access. No custom keyboard is installed. Only the host can add a direct [text selection menu](https://developer.apple.com/documentation/uikit/uitextviewdelegate) item beside Copy. See [writing and image actions](Writing.md).

For a hardware shortcut create **Fix Selection** with **Get Clipboard → Edit Text with Bernard → Show Result → Copy to Clipboard**. Set Text to Clipboard and Task to Proofread or Ask Each Time. Pass the edited text variable to both final actions. Copy the intended selection before running this shortcut. It sends whatever text is currently on the clipboard. Assign it to the Action Button instead of Ask Screen if writing is your priority.

## Action Button

1. Open Shortcuts → **+**. Name it **Ask Screen**. Add **Take Screenshot** first so the original app is still visible. Omit Save to Photo Album.
2. Add **Dictate Text** or **Ask for Input** with type Text. Then add **Ask Bernard About Screen**. Tap the Screenshot field → Select Variable and explicitly pick the first action's **Screenshot**. Choose **Ask anything**. Expand the action and set Question to the dictated text or provided input.
3. Add **Show Result** with the Bernard answer. Optionally add **Copy to Clipboard** or **Speak Text** with the same variable. Run once unlocked and review permission prompts.
4. Go to **Settings → Action Button → Shortcut → Choose a Shortcut → Ask Screen**. Hold the button over a harmless page. The result is text, so you can copy it into any editor. The app and gateway do not save the screenshot. Shortcuts and the host app control their own temporary data.
5. For one-tap replies, duplicate the shortcut, remove the dictation step, set Action to **What should I reply?** and clear Question. Other options include Explain, Summarize, Translate and Fact-check using web search. Search may share derived queries with search providers. Avoid sensitive data.

## Send a recording directly to Astra

Use **Record Audio → Ask Bernard with Audio → Show Result** in Shortcuts. Optionally run **Take Screenshot** before recording and pass that image into the Screenshot field. Choose **Speak Text** after the answer to have iOS read it aloud. [Audio setup and privacy](Voice.md#one-question-with-gpt-63-astra)

## Voice and live sharing

Follow [Talk to Bernard](Voice.md) for **Hey Bernard**, Control Center, Bluetooth, AirPods and screen sharing. The system picker starts sharing. Voice starts separately. End both when done. Protected content may be blank. Older iOS versions use the screenshot shortcut. Bernard does not replace Siri's hardware binding or listen for its own wake word.

## Development and privacy

- For development on this Mac run `./Backend/start`. Pair the simulator with `http://127.0.0.1:8000` using the generated `Backend/.env` token. The iMac installer uses a separate configuration outside the checkout.
- The public repo contains no API key. [Server configuration](Backend/README.md) covers HTTPS, usage estimates, rate limits, model choices and retention. The app uses Responses for text/images and short-lived WebRTC credentials for Realtime. Only initiate live requests with data you want to share. Voice streams audio to OpenAI during the session.
- Optional local history stores up to 30 main-app text prompts and answers in a protected file excluded from backup. Disable it to clear the file. It never stores the original image. Answers can describe its contents. The writing extension and Shortcuts do not add history.
- `BernardCore` is a local Swift package. The app and extensions are configured in `project.yml`. Regenerate with XcodeGen 2.49.1 if adding files through the spec. `swift Tools/Artwork.swift` regenerates the original artwork.
- Run the unit suite with **⌘U** or `xcodebuild -scheme Bernard -destination 'platform=iOS Simulator,name=iPhone 17' test`. The optional integration test requires an isolated mock server. On a booted iPhone simulator, run `Tools/test-simulator <simulator-UDID>` to build with Xcode and execute all tests directly with XCTest against a temporary server on port 18184. For backend tests see [offline verification](Backend/README.md#offline-verification).

## Before relying on it

- [ ] Run demo mode offline, check partial selection with emoji, change the draft before accepting, then test replacement and Undo.
- [ ] Pair over private HTTPS. Confirm mock editing from Notes and a shared image. Check cancellation and the copy-back flow.
- [ ] Enable live mode and check spelling, both languages, My Style, citations, the usage display and history deletion.
- [ ] Verify screenshot input from another app, a dictated question, and an automatic reply shortcut on the physical iPhone.
- [ ] Run the [voice and screen checklist](Voice.md#physical-device-checks-still-required), including both stop controls and protected content.
- [ ] Restart the server Mac, log in and verify connectivity with its display asleep.
