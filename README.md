# android-emulator-coldboot

A small PowerShell script that cold boots your running Android emulators on a timer (every 30 minutes by default). Useful when a long-running emulator gets slow, laggy or starts throwing ANRs.

## Features

- Detects running emulators automatically, no AVD name to configure
- Brings each one back on the same port, so `adb` serials don't change
- Restarts it embedded in Android Studio's **Running Devices** panel
- No extra cmd or emulator window
- Live countdown, colored output and a log file

## Requirements

- Windows with Windows PowerShell 5.1 or later
- Android SDK with `platform-tools` and `emulator` installed, found through `ANDROID_HOME` or the default `%LOCALAPPDATA%\Android\Sdk`

## Usage

Start your emulator, then run:

```powershell
powershell -ExecutionPolicy Bypass -File .\emu-coldboot.ps1
```

Press `Ctrl+C` to stop. The window has to stay open while it runs.

| Parameter | Default | Description |
|---|---|---|
| `-Minutes` | `30` | Minutes to wait between cold boots |
| `-BootTimeoutSec` | `240` | Seconds to wait for a boot before giving up until the next cycle |

Example, restart every 10 minutes:

```powershell
powershell -ExecutionPolicy Bypass -File .\emu-coldboot.ps1 -Minutes 10
```

## Sample output

```
[11:35:02] [INIT ] daemon online
[11:35:03] [SCAN ] targets locked: Pixel_8:5554
[12:05:03] [CYCLE] ======== #1 INITIATED ========
[12:05:03] [KILL ] terminating Pixel_8 @ emulator-5554
[12:05:11] [DEAD ] Pixel_8 flatlined
[12:05:16] [INJCT] cold boot payload -> Pixel_8 on port 5554
[12:05:52] [ROOT ] ACCESS GRANTED :: Pixel_8 online in 41s
```

## How it works

1. Lists running emulators with `adb devices` and resolves their AVD names.
2. When the timer ends, shuts each one down with `adb emu kill`.
3. Starts it again with `-no-snapshot-load` (the cold boot), the same `-port`, and the flags Android Studio uses for embedded emulators.
4. Waits for `sys.boot_completed` to report `1`.

`-grpc <port + 3000>` is passed explicitly: Android Studio streams the screen over gRPC, and the emulator does not start that server on its own when `-port` is given.

## Notes

- Whatever you are doing on the emulator when the timer fires is interrupted. App data is kept.
- Logs are written to `emu-coldboot.log` next to the script.

## License

[MIT](LICENSE). Free to use, modify and share.
