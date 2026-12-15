# laptop-health

A Claude skill that checks the health of a Windows laptop and builds a one-page report: an overall score, the laptop's age, and the real condition of every part.

Made for the moment you get a second-hand or refurbished laptop and want to know what you actually have. It works the same on a laptop you have owned for years.

![The report built from the bundled made-up laptop](docs/overview.png)

## What the report shows

- **Overall health** out of 100, with every deduction listed at the bottom of the page
- **Age**, from the maker's build date when available, otherwise from the model or the processor
- **Battery**: how much of its original charge it still holds, charge cycles, and how long a full charge lasts now compared with when it was new
- **Disk**: SSD or hard disk, wear, errors, hours in use, free space, and measured read speed
- **Processor**: model and generation, and whether it still reaches full speed under a 20-second load
- **Memory**: size, each stick, free slots, the maximum the laptop supports, and recorded errors
- **Windows**: edition, whether it is genuine and activated, and when it was installed and last updated
- **Windows 11**: whether this laptop can run it
- **Security**: antivirus, company lock or remote management, remote-control apps, Windows permission prompts, startup password, anti-theft tracking, security chip
- **Stability**: crashes, sudden shutdowns, disk and hardware errors in the last 30 days
- **Screen and wireless**: size, resolution, panel date, Wi-Fi and Bluetooth versions
- **Device history**: a timeline built from dates found inside the laptop
- **Manual checks**: four quick tests you do on the page itself, for the keyboard, dead dots on the screen, the camera and the speakers

Everything is in one HTML file that works offline. The serial number is shown masked. There is a Print button.

## What it does not do

- **It changes nothing.** The scan only reads. It does not uninstall, clean, update or fix anything.
- **It does not give prices** or tell you whether to buy.
- **It does not guess.** A value the laptop will not report is left out, and the scan records why.

## Quick start: give Claude the folder

The shortest way, and the one this skill was tested with: download this repository as a ZIP, unzip it on the laptop, open Claude Code there and say:

```
The folder "laptop-health" in the folder I just unzipped is a skill. Read its SKILL.md and follow it to check the health of this laptop.
```

## Install

To have the skill available in every session, install it. You need [Claude Code](https://claude.com/claude-code) (the terminal app, or the Code tab of the desktop app) on the Windows laptop you want to check.

In PowerShell:

```powershell
git clone https://github.com/ashmitmittal/laptop-health-skill.git
New-Item -ItemType Directory -Force "$env:USERPROFILE\.claude\skills" | Out-Null
Copy-Item -Recurse -Force laptop-health-skill\laptop-health "$env:USERPROFILE\.claude\skills\"
```

No Git on the laptop? Download the repository as a ZIP from GitHub, unzip it, and copy the `laptop-health` folder into `C:\Users\<you>\.claude\skills\`.

The skill has to run on the laptop itself. In a regular chat, or in a sandboxed session, the commands run on a machine somewhere else.

## Use

Start Claude Code and ask in plain words:

```
Check the health of this laptop.
```

```
I just bought this laptop second-hand. What condition is it in?
```

Windows asks for permission once, because several readings need administrator rights. The scan takes about a minute and the fan may spin up during the processor test. Then the page opens and Claude gives you the result in a few lines.

To see the page without scanning anything, open `laptop-health/examples/demo/laptop-health.html`. It is a made-up laptop.

## How it works

- **The scanner** (`laptop-health/scripts/scan.ps1`) is plain Windows PowerShell 5.1 with nothing to install. It reads Windows' own sources (WMI, the battery report, storage reliability counters, the event log, `winsat` for disk speed) and writes `scan.json`. Each section is isolated, so one failure never stops the rest.
- **Claude** adds what a scan cannot know, such as the model's release year and what the processor is good for, in `notes.json`.
- **The page** (`laptop-health/assets/template.html`) holds the rules. It turns the two files into statuses, the score and the timeline. `laptop-health/scripts/build.ps1` puts the data into the page and reads the summary back through Edge or Chrome.

`laptop-health/references/scoring.md` lists every rule behind the statuses and the score. `laptop-health/references/data-format.md` documents the files.

## Privacy

The scan runs on your laptop and the report stays in a folder on your disk. Nothing is uploaded by the scripts, and the page loads nothing from the internet.

Claude reads `scan.json` to write its notes, so the hardware facts in it, including the serial number, pass through your Claude session. Your documents, photos and browsing are never read.

One optional step sends the serial number to the maker's website to fetch the exact build date. Claude asks before doing it. Currently Lenovo only.

`scan.json` contains the full serial number, so do not post the report folder.

## Limits

- **Windows only.** macOS and Linux are not supported yet.
- **A processor has no health percentage.** The report shows whether it still reaches full speed, and its age.
- **Heat is often not readable.** Many laptops expose only a slow case sensor. When it does not react to load, the report says so and shows no temperature under load.
- **Drive wear depends on the drive.** Some cheap drives always report 0%.
- **Startup password and anti-theft state are read on Lenovo only.**
- **The score is this skill's own number**, not a standard.
- **The manual checks rely on you.** The page cannot see a dead pixel or hear a speaker.

## Status

Run end to end from the packaged skill on one laptop, a Lenovo ThinkPad on Windows 10 with Windows PowerShell 5.1 and Edge: scan, notes, page, summary and the four manual checks, including the camera. The page and its rules are also tested with real clicks in headless Chrome at 1366×768 and 1920×1080.

Not yet confirmed: the scanner's own request for administrator rights. Permission prompts were switched off on the test laptop, so every session there already had them.

## Licence

MIT. See [LICENSE](LICENSE).
