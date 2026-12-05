# V2 connection reliability — 2026-11-26

## Cause

The emulator failure occurred because `adb forward --list` lacked the TV V2 mapping `tcp:18766 -> tcp:8766`. The emulator QR advertises `wss://10.0.2.2:18766`; without that host forward the phone cannot reach the TV. Restoring it made the pinned WSS probe pass. The phone had no saved credential at that time, so a fresh QR/PIN join was also necessary. The user later confirmed connection.

## Fix

- `tools/keep-v2-emulator-bridge.ps1` identifies the sole TV emulator from Android TV features and restores only its V2 WSS forward. It refuses conflicting port ownership and does not assume a serial.
- `tools/install-v2-emulator-bridge.ps1` registers the monitor for the current Windows user at login and starts it hidden. It was installed on this development PC. Remove autostart with `Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name KokeV2EmulatorBridge`; stop the running watcher separately if needed.
- The physical TV QR now selects an IPv4 address from active Wi-Fi/Ethernet instead of the first non-loopback interface. No usable network means no QR endpoint rather than a misleading loopback address.
- A paired physical phone whose saved endpoint is unreachable uses NSD to discover the same TV and session. It still verifies the saved TLS certificate pin and completes the existing participant challenge/response before saving the new endpoint. Certificate mismatch and invalid credentials fail closed. Emulator bridge endpoints never use NSD fallback.

## Evidence

- Controlled removal of the V2 ADB forward: automatically restored within eight seconds.
- Focused Flutter connection tests: 25 passed. Flutter analysis: no issues.
- Focused TV `V2JoinAuthorityTest`: passed.
- Mobile and TV key-safe debug builds: passed. APKs are `mobile_app/build/app/outputs/flutter-apk/app-debug.apk` and `tv_app/app/build/outputs/apk/debug/app-debug.apk`.
- Installed both once with `adb install -r` on role-verified `emulator-5554` (TV) and `emulator-5556` (phone), preserving app data. TV displayed one connected participant afterward.

## Limits

Physical phone/TV devices do not use ADB forwarding. Both must be on a LAN that permits port 8766 and mDNS; guest-Wi-Fi client isolation may block discovery or direct traffic. Physical Xiaomi TV and phone pairing, DHCP address change, and long-outage recovery were not tested. The phone retains its existing bounded retry window and manual Reconnect action after that window. Test first QR/PIN join and reconnect after TV restart/IP change on actual hardware before claiming physical compatibility.