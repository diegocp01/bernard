# Talk to Bernard

1. Connect Bernard to your live [server](Backend/README.md) and turn off demo mode. Set language, voice and text-only replies before starting.
2. Start voice in Bernard and allow microphone access. Wait for **Listening**. Ask a question, then ask a follow-up. Speak over the answer or use the interrupt button to cut it short.
3. To ask about another app, start screen sharing in Bernard on an iPhone running iOS 27 or later. Confirm the system picker. Wait for the sharing indicator, switch apps and ask “What should I reply to the message on my screen?” Keep the content visible until Bernard answers.
4. Stop screen sharing and end the voice conversation separately. Stopping one leaves the other available. Check the iOS capture and microphone indicators before opening sensitive content.

## Hands-free launch

1. In Shortcuts, create a shortcut containing Bernard’s **Talk to Bernard** action. Name it **Start Bernard** and run it once to check microphone permission.
2. In Settings → Accessibility → Vocal Shortcuts, tap **Set Up** or **Add Action**, then **Continue**. Select **Start Bernard** under Shortcuts. Enter **Hey Bernard** and repeat it when prompted. [Apple processes this trigger on device](https://support.apple.com/guide/iphone/use-vocal-shortcuts-iph7f242ea2c/ios). Disable Vocal Shortcuts in Settings to stop that listener.
3. Alternatively, assign **Start Bernard** in Settings → Action Button → Shortcut, or long-press an empty area in Control Center and choose **Add a Control → Talk to Bernard**.

Voice launch opens Bernard. iOS may require unlocking. For an immediate view of the app you were using, use the screenshot shortcut in the [setup guide](README.md). Voice launch alone never authorizes display capture.

## Privacy and cost

- During a live voice session, microphone audio streams directly to OpenAI, including background sounds. Text-only replies still use the mic. The app uses a [short-lived WebRTC credential](https://developers.openai.com/api/docs/guides/realtime-webrtc) from your server. Calls end after five minutes or earlier if interrupted by a connection failure. Each credential counts against the server’s estimated budget. Actual OpenAI charges vary.
- [ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit/capturing-screen-content-on-ios) supplies the most recent display buffer in memory. Sharing alone sends no video. During a spoken turn the model decides whether the question needs a screen image. Recognition can make mistakes. Avoid sharing private notifications, passwords or other people’s sensitive information.
- The [Realtime tool call](https://developers.openai.com/api/docs/guides/realtime-conversations) can request one compressed frame per spoken turn during the same sharing session. An identical JPEG in the same session reuses the previous image. Screen content already sent can remain in the ongoing conversation after sharing stops. End the voice session to start fresh. Small text may be hard to read under WebRTC message limits.
- The simulator lacks the iPhone capture framework. Earlier iOS versions use the one-shot screenshot shortcut. Apple deprecated the legacy [ReplayKit picker](https://developer.apple.com/documentation/replaykit/rpsystembroadcastpickerview) and [broadcast sample handler](https://developer.apple.com/documentation/replaykit/rpbroadcastsamplehandler). This project omits the separate broadcast extension.

## Physical-device checks still required

- [ ] Deny microphone permission, then grant it in iPhone Settings and reconnect.
- [ ] Verify AirPods and speaker routing, spoken interruptions, the interrupt button, English and Spanish, follow-ups and text-only replies.
- [ ] Test Vocal Shortcuts, Control Center and the Action Button after a cold launch and while the app is already open.
- [ ] Cancel the sharing picker. Confirm no active capture. Approve it and ask about a harmless screen in another app. Change the screen, ask again, then stop via iOS and verify capture ends in Bernard.
- [ ] Confirm blank or protected content is unavailable. Try a question after stopping sharing. Bernard should receive no new frame.
- [ ] Check disconnects, the five-minute cutoff and the microphone and capture indicators after stopping both sessions.

## One question with GPT-6.3 Astra

Create a shortcut named **Ask Astra**. For screen questions start with **Take Screenshot**. For audio alone omit that step.

1. Add **Record Audio** and set recording to start immediately and finish on tap. Keep the question under a minute.
2. Add **Ask Bernard with Audio**. Set Recording to the output of Record Audio. Expand the action and optionally set Screenshot to the output of Take Screenshot.
3. Add **Show Result** or **Speak Text** and use the Bernard answer as input. Assign the shortcut to your Action Button or a Vocal Shortcut.
4. With live mode enabled, ask a simple question in English or Spanish. Try again with a harmless screenshot. Verify that canceling the recording sends nothing.

The [Responses API](https://developers.openai.com/api/docs/guides/audio-understanding) receives the recording as raw mono PCM together with the optional image. Bernard does no intermediate transcription. The [Astra model](https://developers.openai.com/api/docs/models/gpt-6.3-astra) returns text. Speak Text uses the iPhone voice. The **Talk** button still uses Realtime for continuous, interruptible conversation. A live audio question goes through your server to OpenAI and can incur API charges.

Shortcuts controls its own recording. If it hands Bernard a memory-backed file, Bernard creates a protected temporary copy for decoding and removes it on completion. The server keeps the request in memory only. Record only what you intend to share.
