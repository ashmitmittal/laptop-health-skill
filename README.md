# laptop-health

Check the health of any Windows laptop in about a minute. You get one page with an overall score, the laptop's age, and the real condition of every part.

Made for the moment you get a second-hand or refurbished laptop and want to know what you actually have. It works the same on a laptop you have owned for years.

## Quick start: just give Claude the link

No coding and no commands to type.

1. On the laptop you want to check, open [Claude Code](https://claude.com/claude-code). In the Claude desktop app it is the **Code** tab.
2. Copy this line, paste it, and press Enter:

```
Install the skill from https://github.com/ashmitmittal/laptop-health-skill and check the health of this laptop
```

3. If Windows asks "Do you want to allow this app to make changes?", click **Yes**. The check needs it to read the battery and disk.

That is all. Claude downloads the skill, checks the laptop, and opens your report. The fan may get loud for a few seconds; that is the processor test.

Only want to see what a report looks like? Paste this instead:

```
Install the skill from https://github.com/ashmitmittal/laptop-health-skill and show me the demo
```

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

## After the first time

The skill stays installed. Next time, open Claude Code and just ask:

```
Check the health of this laptop.
```

```
I just bought this laptop second-hand. What condition is it in?
```

The check has to run on the laptop itself. In a regular Claude chat, or in a cloud session, the commands would run on a machine somewhere else.

## Install by hand

You only need this if the quick start did not work.

With Git, in PowerShell:

```powershell
git clone https://github.com/ashmitmittal/laptop-health-skill.git
New-Item -ItemType Directory -Force "$env:USERPROFILE\.claude\skills" | Out-Null
Copy-Item -Recurse -Force laptop-health-skill\laptop-health "$env:USERPROFILE\.claude\skills\"
```

Without Git: on this page click **Code**, then **Download ZIP**. Unzip it, then tell Claude Code:

```
The folder "laptop-health" inside the folder I just unzipped is a skill. Read its SKILL.md and follow it to check the health of this laptop.
```

To see a report without scanning anything, open `laptop-health/examples/demo/laptop-health.html`. It is a made-up laptop.

## Instructions for Claude

If a person gives you this repository's link and asks you to check their laptop (or to show the demo), do the whole job for them without asking them to run anything.

1. If this computer is not running Windows, say that the check works on Windows only for now, and offer the demo.
2. Download the repository to a temporary folder. With Git: `git clone --depth 1 https://github.com/ashmitmittal/laptop-health-skill.git`. Without Git, in PowerShell: `Invoke-WebRequest -UseBasicParsing -Uri https://github.com/ashmitmittal/laptop-health-skill/archive/refs/heads/main.zip -OutFile "$env:TEMP\laptop-health-skill.zip"; Expand-Archive -Force "$env:TEMP\laptop-health-skill.zip" "$env:TEMP\laptop-health-skill"`. The skill is then in `laptop-health-skill-main\laptop-health`.
3. Install it: copy the `laptop-health` folder into `%USERPROFILE%\.claude\skills\` (create the folder if needed). If that location is not writable, skip this step and use the downloaded copy.
4. Read `laptop-health\SKILL.md` from the copy you installed and follow it for the person's request in this same session. Do not ask them to restart.
5. For the demo, open `laptop-health\examples\demo\laptop-health.html` and say in one line that it is a made-up laptop.

Tell the person in one line that the skill is installed and will be available in future sessions too.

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

Run end to end on one laptop, a Lenovo ThinkPad on Windows 10 with Windows PowerShell 5.1 and Edge: scan, notes, page, summary and the four manual checks, including the camera. That run started from the downloaded folder. The page and its rules are also tested with real clicks in headless Chrome at 1366×768 and 1920×1080.

Not yet confirmed:

- Installing from the link with the one-line quick start.
- The scanner's own request for administrator rights. Permission prompts were switched off on the test laptop, so every session there already had them.

## Licence

MIT. See [LICENSE](LICENSE).
