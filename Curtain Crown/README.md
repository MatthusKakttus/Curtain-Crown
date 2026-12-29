# Curtain Crown

A watch-only app (watchOS 10 and later) that controls the SwitchBot **Curtain 3**
over Bluetooth, straight from the Apple Watch: no iPhone app, hub or account. It
is a Swift port of the curtain part of pySwitchbot; other devices are ignored.

- Open, pause, close, or turn the Digital Crown to pick a position and confirm it.
- Three speeds, as in the SwitchBot app: Standard, Silent and QuietDrift. Silent
  needs firmware 1.1.
- Delay and schedules, read from and stored in the curtain, so they run without
  the watch. They are the same ones the SwitchBot app edits.
- Positions are 0% (closed) to 100% (open), as in Home Assistant. While the
  curtain moves they are estimated between two readings.
- Curtains are named after the last four digits of their Bluetooth address.

## Where things live

| File                        | What                                                 | Ported from                     |
| --------------------------- | ---------------------------------------------------- | ------------------------------- |
| `CurtainProtocol.swift`     | Command bytes, advertisement and status parsing      | `curtain.py`, `base_cover.py`   |
| `CurtainPlanProtocol.swift` | Bytes of the delay and the schedules                 | See below                       |
| `CurtainPlan.swift`         | Reading and changing the delay and the schedules     |                                 |
| `CurtainConnection.swift`   | Connecting, retries, one packet at a time, idle exit | `device.py`                     |
| `CurtainScanner.swift`      | Bluetooth scan, Curtain 3 detection                  | `adv_parser.py`, `discovery.py` |
| `Curtain.swift`             | State of one curtain, following it while it moves    | `curtain.py`                    |
| `CurtainMotion.swift`       | Estimated position while a curtain moves             |                                 |
| `SimulatedCurtain.swift`    | Demo curtain, also used in the simulator             |                                 |
| `AboutView.swift`           | Privacy policy, support address and license          |                                 |

The `Curtain Crown` target holds no code: it is the container the App Store requires
around a watch-only app. Run the `Curtain Crown Watch App` scheme.

The texts for App Store Connect are in [`AppStore/testflight.md`](AppStore/testflight.md),
the privacy and support pages in [`docs`](../docs).

## Delay and schedules

pySwitchbot does not cover these. The commands come from the
[protocol notes of ha-switchbot-ble](https://github.com/KifKick/ha-switchbot-ble/blob/main/docs/curtain-3.md)
and were checked on a single Curtain 3 with firmware 1.2: read, write, add,
delete, and cancel.

| Packet                                    | What                                 |
| ----------------------------------------- | ------------------------------------ |
| `570f468101`                              | Is there a delay, how many schedules |
| `570f4606`                                | Read the delay                       |
| `570f450601 {time} {move}`                | Set the delay: Unix time, 4 bytes    |
| `570f450600`                              | Cancel the delay                     |
| `5708 {n}6`                               | Read schedule `n`, from 0            |
| `5709 {n}6 {flags} {days} {h} {m} {move}` | Write schedule `n`                   |
| `570902 {count}`                          | Set the number of schedules          |
| `57000501 {time}`                         | Set the clock: Unix time, 8 bytes    |

- `flags`: `80` on, plus the speed. The delay has the speed before its move.
- `days`: bit 0 is Monday, `80` alone means once. Some other SwitchBot devices
  start with Sunday.
- Writing schedule `n` makes it the last one. The curtain keeps those behind it
  in memory but ignores them until `570902` sets the number of schedules again,
  so that always comes last.
- `move`: `0105ff {position}`, for a single curtain. Pairs are not supported.
- Times and days are in UTC, and the curtain knows nothing of clock changes:
  after one, its schedules happen an hour earlier or later until they are edited.

## While the curtain moves

Seen on the same curtain:

- Advertisements lag behind by up to several seconds, so they are ignored while
  the app is connected and asks for the position itself.
- Standard moves about 10% per second, Silent 6% and QuietDrift 0.7%. QuietDrift
  only starts after about 11 seconds.

## Tests

```sh
xcodebuild test -project "Curtain Crown.xcodeproj" \
  -scheme "Curtain Crown Watch App" \
  -destination 'platform=watchOS Simulator,name=Apple Watch Series 9 (45mm),OS=10.0' \
  -destination 'platform=watchOS Simulator,name=Apple Watch Series 12 (46mm),OS=27.2'
```
