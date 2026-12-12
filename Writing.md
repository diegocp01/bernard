# Proofread a selection

**Inside Bernard** select a passage in the draft, tap **Bernard → Proofread** or **Rewrite** in the selection menu, then review the suggestion. Only the selected text is used for the edit. If the draft changes, make a fresh selection.

**In another app** select the words, tap **Share** in the selection menu, then **Bernard** in the list of actions. Tap the arrow or **More** if Share is hidden. The host app controls its [selection menu](https://developer.apple.com/documentation/uikit/uieditmenuinteraction). Bernard cannot add buttons alongside Copy and Paste in every app.

1. Check **Original** before sending. Some apps share the entire document or a link. Cancel if the preview differs from your selection.
2. Tap **Proofread**, **Rewrite**, or **More tools** for Shorten, Professional, Casual, My Style, Translate, Reply and Summarize. You can also enter a question and tap the arrow. Bernard settings control your writing style and translation language.
3. Compare the answer with the original. **Try again** repeats the request. **Other tools** lets you use another action on the same original. **Cancel** closes without copying.
4. **Copy & Close** places plain text on this iPhone’s clipboard for five minutes and [returns the result to the host](https://developer.apple.com/documentation/foundation/nsitemprovider). If the original remains, select it and tap **Paste**. Automatic replacement depends on the host.

## Pin the action

In Notes, select some text and open **Share**. Scroll to the bottom of the action list and tap **Edit Actions**. Tap **+** next to **Bernard**, drag its handle near the top of **Favorites**, and tap **Done**. Repeat in another app if its actions differ. [Share sheet guide](https://www.idownloadblog.com/2020/04/21/customize-share-sheet-iphone-ipad/)

If the source app has no Share action for text, copy just the passage and paste it into Bernard’s draft. No custom keyboard or Full Access permission is needed.

## Shortcuts and images

- To make a dedicated shortcut, create a new shortcut, enable **Show in Share Sheet** in Details, and set its input type to **Text**. Add **Edit Text with Bernard**, set Task to **Proofread** and Text to **Shortcut Input**, then add **Show Result** with the edited text. This shortcut starts the request immediately when run. Duplicate it and choose **Rewrite** for a second shortcut.
- Share a single screenshot or photo to **Bernard** for **Reply**, **Explain**, **More tools** or a custom question. Bernard creates a smaller JPEG in memory. The extension does not save images to Photos.

## Device checks

- [ ] In demo mode, select `teh  test` in Notes, choose Share → Bernard → Proofread and confirm the preview reads `The test`. Cancel and check that Notes is unchanged.
- [ ] Repeat with Copy & Close. Check whether the host accepted the returned text before pasting. Check emoji, accented letters, line breaks, long passages and dark mode.
- [ ] Try the draft’s selection menu inside Bernard. Confirm surrounding words stay unchanged when applying an edit.
- [ ] With a paired test server, confirm that opening and closing the share action makes no API call. Check each tool, retries, unavailable-server messages and the separate Shortcuts action.
- [ ] Share a single image. Confirm its preview is correct and the server only receives it after choosing a tool or submitting a question.
