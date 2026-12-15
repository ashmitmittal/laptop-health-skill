# Files in a report folder

| File | Written by | What it is |
| --- | --- | --- |
| `scan.json` | `scripts/scan.ps1` | Raw facts read from the laptop. Contains the full serial number. |
| `notes.json` | Claude | Facts the scan cannot know. Optional. |
| `laptop-health.html` | `scripts/build.ps1` | The report. One file, works offline. |
| `summary.json` | `scripts/build.ps1` | The score and part statuses, read back from the page. |

## scan.json

Every key is always present. A value the laptop would not give is `null`, and `notes` says why.

- `meta`: `scannedAt`, `admin`, `durationSeconds`.
- `system`: `manufacturer`, `modelName`, `modelNumber`, `machineType` (Lenovo only), `serial`, `biosVersion`, `biosDate`.
- `cpu`: `name`, `cores`, `threads`, `baseMHz`, `temperatureRestC`, `temperatureLoadC`, `effectiveMHzLoad` (average clock during the 20-second load), `throttled`, `throttleEvidence`.
- `memory`: `totalGB`, `usableGB`, `slotsTotal`, `slotsUsed`, `maxGB`, `sticks[]`, `memoryErrorEvents`.
- `disks`: `physical[]` (`model`, `type`, `bus`, `sizeGB`, `health`, `wearPercent`, `powerOnHours`, `temperatureC`, `readErrors`, `writeErrors`, `hostsC`), `volumes[]`, `sequentialReadMBpsC`.
- `battery`: `designMWh`, `fullChargeMWh`, `cycleCount`, `chargePercent`, `maker`, `name`, `chemistry`, `manufactureDate`, `runtimeAtFullChargeNowMinutes`, `runtimeAtDesignCapacityMinutes`.
- `display`: `widthPx`, `heightPx`, `sizeInches`, `refreshHz`, `panelMaker`, `panelProductCode`, `panelYear`, `panelWeek`.
- `gpu`, `wireless` (`wifiAdapter`, `radioTypes`, `bluetoothPresent`, `bluetoothVersion`).
- `windows`: `edition`, `version`, `build`, `installDate`, `activated`, `licenceChannel`, `latestUpdateDate`, `secureBoot`, `tpmPresent`, `tpmVersion`, `bitlockerC`, `defenderInstalled`, `defenderRealTimeProtection`, `antivirusProducts`.
- `security`: `domainJoined`, `azureAdJoined`, `mdmEnrolled`, `remoteAccessApps`, `remoteDesktopEnabled`, `uacEnabled`, `biosPasswordSet` (Lenovo only), `computrace` (Lenovo only), `computraceAgentFilePresent`.
- `stability` (System event log, last 30 days): `logCoverageDays`, `windowDays`, `unexpectedShutdowns`, `blueScreens`, `diskErrors`, `wheaErrors`, `lastUnexpectedShutdown`, `lastBlueScreen`.
- `notes`: one line for every value left `null`.

Dates are `yyyy-MM-dd`. Sizes in GB are binary, as Windows shows them.

## notes.json

All fields are optional. Leave a field out unless you are sure of it.

```json
{
  "model": "Lenovo ThinkPad T480",
  "madeYear": 2018,
  "madeBasis": "Lenovo released the ThinkPad T480 in 2018.",
  "built": "2019-03-11",
  "builtBasis": "Build date from Lenovo's records for this serial number.",
  "original": { "disk": "256 GB" },
  "cpu": {
    "goodFor": "Fine for browsing, office work and video calls.",
    "short": "Core i5",
    "genLabel": "8th generation",
    "year": 2017,
    "w11": true
  },
  "windows10End": "October 2027",
  "history": [
    { "date": "2019-03-15", "title": "Shipped to the Netherlands", "text": "Lenovo's records show it left the factory for the Netherlands." }
  ],
  "showSerial": false
}
```

- `model`: display name.
- `madeYear`, `madeBasis`: the model's release year and one sentence saying where that comes from. Used when there is no `built`.
- `built`, `builtBasis`: the real build date (`yyyy-MM` or `yyyy-MM-dd`) from the maker's records. Takes priority over `madeYear`.
- `original.disk`: the disk size the laptop left the factory with. The Disk section then says the current drive was fitted later.
- `cpu.goodFor`: what the processor handles, in plain words.
- `cpu.short`, `cpu.genLabel`, `cpu.year`, `cpu.w11`: only for a processor the page does not recognise. The page recognises Intel Core i3 to i9 from the 2nd generation on, and AMD Ryzen. `w11` is whether Microsoft lists the processor as supported for Windows 11.
- `windows10End`: when Windows 10 security updates stop. The page defaults to "October 2027"; change it if Microsoft has moved the date.
- `history`: extra timeline entries. Each needs a `date` (`yyyy`, `yyyy-MM` or `yyyy-MM-dd`), a `title` and a `text`, and a source you can name.
- `showSerial`: `true` shows the full serial on the page. Default is masked.

## What the page works out by itself

Statuses, the score, every fact line, the timeline entries for the processor, screen panel, BIOS, Windows install, last sudden shutdown and the scan date. See `scoring.md`.
