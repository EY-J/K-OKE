param(
    [string]$LanAddress,
    [ValidateRange(1025,65535)][int]$RelayPort = 18767,
    [switch]$Remove
)

$ErrorActionPreference = 'Stop'
$ruleName = 'K-OKE TV Emulator Relay 18767'
$administrator = [Security.Principal.WindowsPrincipal]::new([Security.Principal.WindowsIdentity]::GetCurrent())
if (-not $administrator.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw 'Run this firewall helper from an Administrator PowerShell window.'
}

$existing = Get-NetFirewallRule -DisplayName $ruleName -ErrorAction SilentlyContinue
if ($Remove) {
    if ($existing) { $existing | Remove-NetFirewallRule }
    Write-Output 'The K-OKE physical-phone relay firewall rule is removed.'
    return
}
if ($existing) { throw 'The K-OKE relay rule already exists. Inspect it before changing it.' }
if ($RelayPort -ne 18767) { throw 'Only the documented K-OKE relay port 18767 is permitted.' }
if (-not $LanAddress) { throw 'Specify the laptop Wi-Fi or Ethernet IPv4 with -LanAddress.' }
$address = [Net.IPAddress]::Parse($LanAddress)
if ($address.AddressFamily -ne 'InterNetwork' -or [Net.IPAddress]::IsLoopback($address)) {
    throw 'A LAN IPv4 address is required.'
}
$entry = [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() |
    Where-Object { $_.OperationalStatus -eq 'Up' -and $_.NetworkInterfaceType -in @('Wireless80211','Ethernet') } |
    ForEach-Object { $_.GetIPProperties().UnicastAddresses } |
    Where-Object { $_.Address.IPAddressToString -eq $LanAddress } |
    Select-Object -First 1
if (-not $entry) { throw 'The address is not on an active Wi-Fi or Ethernet interface.' }
$ipBytes = $address.GetAddressBytes()
$maskBytes = $entry.IPv4Mask.GetAddressBytes()
$maskBits = -join ($maskBytes | ForEach-Object { [Convert]::ToString($_,2).PadLeft(8,'0') })
if ($maskBits -notmatch '^1+0+$') { throw 'The LAN subnet mask is invalid.' }
$prefix = $maskBits.IndexOf('0')
$networkBytes = New-Object byte[] 4
for ($i=0; $i -lt 4; $i++) { $networkBytes[$i] = [byte]($ipBytes[$i] -band $maskBytes[$i]) }
$subnet = "$([Net.IPAddress]::new($networkBytes).IPAddressToString)/$prefix"
$powershell = (Get-Command powershell.exe).Source

New-NetFirewallRule -DisplayName $ruleName -Direction Inbound -Action Allow `
    -Protocol TCP -LocalAddress $LanAddress -LocalPort $RelayPort `
    -RemoteAddress $subnet -Program $powershell -Profile Any -Enabled True | Out-Null
Write-Output "K-OKE relay firewall rule added for $($LanAddress):$RelayPort from $subnet only."
