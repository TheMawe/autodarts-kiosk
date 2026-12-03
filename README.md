# autodarts-kiosk

Turns a used thin client into a dedicated dart machine. Power on, and ~37 s later the [Autodarts](https://autodarts.io) board view is running fullscreen on a touch display next to the board. No desktop, no popups, no keyboard.

## Hardware

```
Smart plug (Home Assistant)
 ├─ Dell Wyse 5070 · Celeron J4105 · Q4OS (Debian 13) · KDE Plasma (Wayland)
 │   ├─ 3× USB camera 1080p  →  Autodarts (dart detection)
 │   ├─ 15.6" touch display, portrait  →  Chromium kiosk (this repo)
 │   └─ Darts-hub  →  darts-caller (announcer)  →  darts-wled
 └─ ESP32 running WLED  →  241 WS281x LEDs around the board
```

LEDs react to the game: player color while idle, effects on bust, leg and match win, dedicated animation on 180. Home Assistant tracks 180s on a counter and an LED pixel clock.

## What `kiosk-setup.sh` does

Idempotent, safe to re-run.

- **Kiosk launcher** (`autodarts-kiosk`): Chromium `--kiosk`, waits for network, suppresses the restore bar, restarts Chromium on crash. The board URL stays on the device (`~/.config/autodarts-kiosk/url`).
- **On-screen keyboard:** Maliit, opens on touch input in text fields.
- **KWin script** (`kwin-autodarts-kiosk/`): KWin shrinks the active window when the on-screen keyboard opens and never restores it, leaving the taskbar visible. The script detects when the keyboard closes and re-applies fullscreen.
- **Silent boot:** hidden GRUB, no splash, autologin, black background.
- **No interruptions:** no screen lock, no dimming, permanent do-not-disturb, DrKonqi crash dialogs masked, power button = clean shutdown.
- **Debloat:** printing, Bluetooth, KDE Connect, software center, legacy desktop leftovers removed.
- Darts-hub starts minimized (KWin window rule). Persistent journal capped at 100 MB.

## Usage

Requires Autodarts, Darts-hub and a Chromium profile logged in to Autodarts.

```sh
git clone https://github.com/TheMawe/autodarts-kiosk.git
bash autodarts-kiosk/kiosk-setup.sh   # prompts for sudo
sudo reboot
```

## Notes

- **The three identical cameras report the same serial number.** Autodarts maps them by `/dev/videoN`, i.e. enumeration order. Don't swap USB ports.
- All cameras share one USB 2.0 bus. 3× 1080p @ 25 fps runs stable.
- Autodarts uses about half of the J4105's four cores at ~55 °C. The whole setup draws ~40 W at the plug.

## How it was built

Built AI-first: a self-hosted agent analyzed the machine over SSH, I decided what the kiosk should do and tested it at the board, the agent wrote and rolled out the scripts. Script comments are in German.

## License

MIT
