---
name: laptop-health
description: Check the health of a Windows laptop and build a one-page health report. The page gives an overall score out of 100, the laptop's age, and the condition of every part with full details (battery capacity and runtime, disk wear and speed, processor, memory, Windows licence, antivirus and locks, crashes, screen, wireless), plus a timeline of the laptop's life and four quick checks the person does by hand (keyboard, screen, camera, speakers). Use this skill whenever someone wants to check, test, inspect or diagnose a laptop or PC, asks about battery health, how old a laptop is, whether a second-hand, used or refurbished laptop is in good condition, or wants a health report before buying, selling or giving away a laptop ("check this laptop", "is my battery ok", "how healthy is this laptop", "I just bought a used laptop").
---

# Laptop health report

You turn "is this laptop okay?" into one HTML page: an overall health score, the laptop's age, and every part with its real numbers.

The person may not be technical. It should feel like this: they ask, they approve one Windows prompt, a page opens, and you give the result in a few lines.

The work is split in two:

- **The engine** (`scripts/scan.ps1`, `scripts/build.ps1`, `assets/template.html`) reads the laptop, applies the rules and builds the page. Do not rewrite it or hand-edit the page for one person. It is tested; code written fresh per run is not.
- **You** run the steps, add a few facts the engine cannot know (`notes.json`), and tell the person the result.

## Rules that do not bend

- **Read-only.** Never change a setting, uninstall anything, or "fix" what the report finds. If the person wants a fix, explain the steps and let them do it.
- **Health only.** Do not give prices, resale values or advice on whether to buy, unless the person asks for it.
- **Never invent a value.** If the scan could not read something, the page leaves it out. Do not fill gaps from memory.
- **Their own laptop, or one they are allowed to check.** The scan needs administrator rights once.
- **The serial number stays private.** The page shows it masked. Do not print the full serial in chat, and do not send it anywhere unless the person agrees (see the optional step).

## What it needs

- **Windows 10 or 11**, with commands running on the laptop being checked: Claude Code in a terminal, or the Code tab of the desktop app. In a cloud sandbox the scan would describe the sandbox. macOS and Linux are not supported yet; say so and stop.
- Windows PowerShell 5.1, which every Windows 10 and 11 has. Nothing to install.
- No internet is needed for the scan or the page.

Below, `<skill>` is this skill's folder and `<run>` is a new folder for this report, for example `laptop-health-report` on the Desktop.

## Workflow

### 1. Scan

Say one line first: "Checking this laptop. Windows will ask for permission once. It takes about a minute, and the fan may spin up."

```
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\scan.ps1" -OutDir "<run>"
```

The script asks Windows for administrator rights by itself (the person clicks Yes), runs a 20-second processor load, and writes `<run>\scan.json`. If the person clicks No, it still scans, with fewer details. It prints one line when it is done.

### 2. Add what the engine cannot know

Read `<run>\scan.json`, then write `<run>\notes.json`. Every field is optional; leave out anything you are not sure of.

```json
{
  "model": "Lenovo ThinkPad T480",
  "madeYear": 2018,
  "madeBasis": "Lenovo released the ThinkPad T480 in 2018.",
  "cpu": { "goodFor": "Fine for browsing, office work and video calls. Video editing and games will feel slow." }
}
```

- `model`: the name a person would say. Drop factory codes ("ThinkPad T480 W10DG" becomes "Lenovo ThinkPad T480").
- `madeYear` and `madeBasis`: the year this model came out, only if you know it. Without it the page estimates from the processor.
- `cpu.goodFor`: one or two plain sentences on what this processor handles and what it does not.

`references/data-format.md` lists the other fields (an exact build date, the original disk size, extra timeline entries, and overrides for processors the page does not recognise).

### 3. Build and open the page

```
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill>\scripts\build.ps1" -Dir "<run>" -Open
```

This writes `<run>\laptop-health.html`, opens it, and prints a short summary read from the page itself (score, age, parts by status). Use those numbers. Do not work the score out yourself.

If it prints "SUMMARY not available", the page was still built. Tell the person it is open and describe the findings from `scan.json` without quoting a score.

### 4. Tell the person

About ten lines, plain words:

1. The score and grade, and the age.
2. Each weak part in one line, with its number ("Battery holds 40% of its original charge, about 2 h 48 min").
3. Ageing parts in one line together.
4. What the scan could not read on this laptop, if anything matters.
5. One next step: "Scroll to Manual checks on the page and do the four quick tests."

Do not paste the whole report into chat. The page has the detail.

### Optional: exact build date from the maker

For a Lenovo laptop, Lenovo's support site can return the factory build date and the original configuration for a serial number. This sends the serial number to Lenovo, so **ask first** in one line. If the person says yes, follow `references/maker-lookup.md`, add `built`, `original` and `history` to `notes.json`, and run step 3 again. If the lookup fails, skip it without fuss.

## Reading the result honestly

- **A processor has no health percentage.** The page shows whether it still reaches full speed, and its age.
- **Heat is often not readable.** Many laptops expose only a case sensor. When it does not move under load, the page says so instead of showing a temperature under load.
- **A drive reporting 0% wear** may be new, or may not report wear at all. Cheap drives often do not.
- **A sudden shutdown** is also recorded when someone holds the power button or the battery runs out.
- **"No antivirus"** means Windows Defender is off or missing and Windows lists no other antivirus. If Defender's files are missing altogether, the copy of Windows has been modified; a clean install from Microsoft's own tool restores it.
- **Permission prompts (UAC) off** means programs can change the system without Windows asking. Mention it when the scan finds it, even if Security is already weak for another reason.
- **The score is this skill's own number**, not a standard. `references/scoring.md` has every rule, and the page shows the breakdown.
