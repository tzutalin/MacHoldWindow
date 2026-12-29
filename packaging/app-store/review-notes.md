# App Review notes (paste into App Store Connect › App Review Information › Notes)

HoldWindow is a menu-bar utility: it has no Dock icon and no main window. Look for the dashed-rectangle icon in the menu bar.

How to test:
1. Launch HoldWindow. A "Set Up HoldWindow" window explains the one permission it needs: Accessibility. Click Open System Settings. In Privacy & Security › Accessibility, click +, choose HoldWindow from Applications and turn it on. The setup window turns green by itself.
2. From the menu-bar icon choose New Frame. An empty frame with a handle bar appears.
3. Open any app window, such as TextEdit › New Document. Drag it by its title bar over the frame and release. The window snaps into the frame. You can also use Adopt Window… in the menu.
4. Drag the frame by its bar or resize it with the grip at the right end of the bar, and the window follows. Click the layout button (second on the bar) and choose Left Half, a quarter or another preset; the frame and window move there. Click the pin button to keep the frame on top; click the bar to bring the window to the front. Click the window's green full-screen button and it fills the frame.
   Optional: in the setup window (menu › Permissions Guide…) click Allow Screen Recording and turn HoldWindow on, then Quit & Reopen. Pin a frame holding a window, then click another app's window so it covers the pinned one: a live view of the pinned window stays on top. Click it to switch to the real window.
5. Drag the window out of the frame to release it.

Why Accessibility is needed: macOS only allows moving and resizing another app's window through the Accessibility API. HoldWindow uses it only on windows the user explicitly puts in a frame. It doesn't read window contents or monitor the keyboard.

Why Screen Recording is requested (optional): macOS doesn't let an app float another app's window. When a pinned window is covered, HoldWindow uses ScreenCaptureKit to capture only that one window and draws it on screen above the window that covers it, so it stays in view. The image is never saved, recorded to a file, analysed or transmitted, and capture stops as soon as the window is uncovered or unpinned. Every other feature works without this permission.

Privacy: no data is collected, there is no account and the app makes no network requests. The Help menu opens the website, privacy policy and support page in the browser.

Contact: TzuTa Lin, tzu.ta.lin@gmail.com
