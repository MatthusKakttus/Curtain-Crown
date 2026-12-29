# App Store Connect texts

## App

- Platform: watchOS. Name: Curtain Crown. Bundle ID: `com.matthusk.CurtainCrown`
- Privacy policy: https://matthuskakttus.github.io/Curtain-Crown/privacy.html
- Support: https://matthuskakttus.github.io/Curtain-Crown/support.html
- App privacy: Data Not Collected

## Beta app description

Curtain Crown controls the SwitchBot Curtain 3 from your Apple Watch, over Bluetooth only: no iPhone
app, hub, account or internet connection. Open, pause and close the curtain, pick a position
with the Digital Crown, choose its speed, and manage the delay and schedules stored in it.

You need a Curtain 3 that is already set up and calibrated. Without one, tap Try the Demo.

Curtain Crown is an independent app. It is not made by, affiliated with or endorsed by SwitchBot.

## What to test

- Opening, pausing, closing, and moving to a position with the crown.
- The three speeds. QuietDrift takes about ten seconds to start.
- Adding, editing and deleting schedules, and the delay.

Note your schedules before you change them: this has only been tested with one Curtain 3, on
firmware 1.2. Delay and schedules do not work with paired curtains. Quit the SwitchBot app on
your other devices if the curtain does not respond. In your feedback, please include the
curtain's firmware version.

## Review notes

Curtain Crown is a watch-only app that controls a motorised curtain opener, the SwitchBot Curtain 3,
over Bluetooth Low Energy. There is no account and no server, and the app never uses the
internet.

WITHOUT THE HARDWARE
1. Open the app and tap Try the Demo. Bluetooth access can be refused.
2. Tap Demo Curtain, then the open, pause and close buttons.
3. Turn the Digital Crown and tap Move Here.
4. Tap the "..." button to change the speed, set a delay, or edit schedules.
The simulated curtain uses the same screens and commands as a real one.

WITH THE HARDWARE
This video shows the app on an Apple Watch moving a real Curtain 3: VIDEO_LINK

THIRD-PARTY NAMES
SwitchBot is only named to say which device the app works with, and which other app edits its
schedules. The app's name, icon and design are its own, and the About screen says that it is
independent. The commands come from pySwitchbot, an open-source library (MIT license, included
in the About screen), and from SwitchBot's public Bluetooth documentation:
https://github.com/OpenWonderLabs/SwitchBotAPI-BLE

BLUETOOTH
Only used to find Curtain 3 devices nearby and to control them.

## Video

Film the watch with another camera, not as a screen recording, with the curtain in view:

1. The app opens on the watch and finds the curtain.
2. Open, pause, close.
3. Crown to a position, Move Here, the curtain stops there.
4. The options, a schedule being saved.
