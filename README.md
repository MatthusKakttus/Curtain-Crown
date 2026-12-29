# Curtain Crown

<table>
  <tr>
    <td>
      <a href="https://testflight.apple.com/join/dVH38WgQ"><img src="docs/icon.png" width="96" height="96" alt="Curtain Crown icon"></a>
    </td>
    <td>
      <a href="https://testflight.apple.com/join/dVH38WgQ"><img src="docs/testflight.svg" width="190" height="56" alt="Join the beta on TestFlight"></a><br>
      Waiting for Apple's review: the app will be available<br>
      on TestFlight once it is approved.
    </td>
  </tr>
</table>

A watchOS app that controls the **SwitchBot Curtain 3** straight from the wrist,
over Bluetooth only: no iPhone app, hub, account or internet connection.

This is a fork of [pySwitchbot](https://github.com/sblibs/pySwitchbot), the
Python library the app's curtain support is ported from.

## Only the Curtain 3

The Curtain 3 is the only device this app supports. I don't own any other
SwitchBot device, so I can't test them. For anything else, use
[pySwitchbot](https://github.com/sblibs/pySwitchbot) itself.

## What it does

- Open, pause and close the curtain, or pick a position with the Digital Crown.
- Choose between the Standard, Silent and QuietDrift speeds.
- Set or cancel a delay.
- Add, edit, turn off and delete schedules. The curtain stores them, up to five,
  so they run without the watch.
- Show the battery level, and the position while the curtain moves.
- Try all of it with a demo curtain, without a Curtain 3.

## Requirements

- An Apple Watch with watchOS 10 or later.
- A Curtain 3 that has been set up and calibrated in the SwitchBot app.

## Installing

Once Apple has approved the beta, install the app with
[TestFlight](https://testflight.apple.com/join/dVH38WgQ). It is not on the App Store.

To build it yourself, on a Mac with Xcode 27:

1. Open `Curtain Crown/Curtain Crown.xcodeproj` in Xcode.
2. Under Signing & Capabilities, choose your own team and change the bundle
   identifiers, for all targets.
3. Select the `Curtain Crown Watch App` scheme and your watch, then run.
4. Allow Bluetooth when the watch asks, and stay close to the curtain.

If the curtain does not show up or does not respond, quit the SwitchBot app on
your other devices: it may be holding the connection.

## Limits

- Tested with one Curtain 3 on firmware 1.2. Silent needs firmware 1.1.
- Delay and schedules do not work with two curtains paired to open from the
  middle.
- The curtain stores times in UTC. After a clock change, its schedules run an
  hour earlier or later until they are edited.
- QuietDrift takes about ten seconds to start moving.

The [app's own README](Curtain%20Crown/README.md) covers the code, the
Bluetooth commands and the tests.

## Privacy and support

The app collects no data: see the
[privacy policy](https://matthuskakttus.github.io/Curtain-Crown/privacy.html). For help,
see the [support page](https://matthuskakttus.github.io/Curtain-Crown/support.html) or
open an [issue](https://github.com/MatthusKakttus/Curtain-Crown/issues).

## The Python library

The rest of this repository is pySwitchbot as it was when the app was made. It
is kept as a reference and is not maintained or released from here. Please
report problems with the library [upstream](https://github.com/sblibs/pySwitchbot/issues).

## Credits and license

Thanks to the [pySwitchbot](https://github.com/sblibs/pySwitchbot) contributors,
and to [ha-switchbot-ble](https://github.com/KifKick/ha-switchbot-ble) for its
notes on delays and schedules.

[MIT](LICENSE). An independent app, not made by, affiliated with or endorsed by
SwitchBot.
