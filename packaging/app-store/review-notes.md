# App Review notes (paste into App Store Connect › App Review Information › Notes)

HoldWindow is a menu-bar utility: it has no Dock icon and no main window. Look for the dashed-rectangle icon in the menu bar.

How to test:
1. Launch HoldWindow. A "Set Up HoldWindow" window explains the one permission it needs: Accessibility. Click Open System Settings. In Privacy & Security › Accessibility, click +, choose HoldWindow from Applications and turn it on. The setup window turns green by itself.
2. From the menu-bar icon choose New Frame. An empty frame with a handle bar appears.
3. Open any app window, such as TextEdit › New Document. Drag it by its title bar over the frame and release. The window snaps into the frame. You can also use Adopt Window… in the menu.
4. Drag the frame by its bar or resize it with the grip at the right end of the bar, and the window follows. Click the pin button on the bar to keep the frame on top; click the bar to bring the window to the front. Click the window's green full-screen button and it fills the frame.
5. Drag the window out of the frame to release it.

Why Accessibility is needed: macOS only allows moving and resizing another app's window through the Accessibility API. HoldWindow uses it only on windows the user explicitly puts in a frame. It doesn't read window contents, record the screen or monitor the keyboard.

Privacy: no data is collected, there is no account and the app makes no network requests. The Help menu opens the website, privacy policy and support page in the browser.

Contact: TzuTa Lin, tzu.ta.lin@gmail.com
