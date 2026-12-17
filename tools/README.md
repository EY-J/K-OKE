# Emulator V2 bridge

The two emulators need a host ADB forward for pinned WSS: `tcp:18766 -> tcp:8766`. Physical devices use direct LAN WSS on port 8766.

A physical Phone talking to a TV **emulator** uses the separate [LAN relay helper](connect-physical-phone-to-tv-emulator.ps1) and a companion QR displayed on the laptop. Its path is Phone → laptop LAN port 18767 → loopback ADB forward 18766 → TV emulator port 8766. It forwards raw TCP and keeps the TV's TLS and certificate pin. See [developer setup](../docs/09-DEVELOPER-SETUP.md#physical-phone-to-tv-emulator-testing) for the narrowly scoped Windows Firewall rule and cleanup.

For a one-time, conflict-safe check after starting the emulators, run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\connect-emulator-session.ps1` from the repository root. It discovers the TV and running phones, restores the forward if absent, and tests TV TCP reachability. If more than one TV emulator is running, add `-TvSerial emulator-XXXX`. A successful TCP check does not replace the current QR/PIN and pinned-WSS join check.

Run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\install-v2-emulator-bridge.ps1` once. It installs current-user Windows autostart and starts a hidden monitor that discovers the TV emulator and repairs the forward after ADB/emulator restarts. It never handles QR, PIN, API keys, or credentials. Run `powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\keep-v2-emulator-bridge.ps1 -Once` for one immediate check.

Remove autostart with `Remove-ItemProperty 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name KokeV2EmulatorBridge`; stop the current watcher separately if desired. See [connection evidence](../docs/104-V2-CONNECTION-RELIABILITY.md).
