# How statuses and the score are worked out

The rules live in `assets/template.html` (`makeReport`). This file describes them. The score is this skill's own number, not a standard.

## Status of each part

| Part | Weak | Ageing | Healthy |
| --- | --- | --- | --- |
| Battery | holds under 50% of its original charge | 50% to 79% | 80% or more |
| Processor | slows down under the 20-second load | 2 cores or fewer, or a design 8 or more years old | otherwise |
| Windows 11 | | processor not supported, or no TPM 2.0 | already on Windows 11, or can be upgraded |
| Disk | reports a health problem, or 80% or more worn | 50% or more worn, a hard disk, or any read or write errors | otherwise |
| Memory | Windows has recorded memory errors | less than 8 GB | otherwise |
| Windows | not activated | | activated |
| Security | managed by an organisation, anti-theft tracking active, or no antivirus | a remote-control app is installed, a BIOS password is set, or Windows permission prompts (UAC) are off | otherwise |
| Stability (30 days) | 3 or more crashes | any crash, any disk or hardware error, or 3 or more sudden shutdowns | otherwise |

Screen is "Check by hand" until the person runs the screen check, then Healthy or Weak. Wireless is listed as "Detected" and has no status.

"No antivirus" means Windows Defender's real-time protection is off or absent and Windows Security Center lists no other antivirus.

## Score

Every laptop starts at 100. Points come off:

| Finding | Points |
| --- | --- |
| Battery below 100% of original capacity | 0.35 for each missing percent, rounded |
| Processor slows down under load | 8 |
| Processor has 2 cores or fewer | 4 |
| Cannot run Windows 11 | 5 |
| Drive reports a health problem | 40 |
| Drive wear | 0.3 for each percent worn, rounded |
| Hard disk instead of an SSD | 6 |
| Drive has recorded errors | 10 |
| Memory errors recorded | 15 |
| Less than 8 GB of memory | 5 |
| Windows is not activated | 5 |
| Managed by an organisation | 15 |
| Anti-theft tracking is active | 15 |
| No antivirus protection | 5 |
| Startup (BIOS) password is set | 5 |
| Permission prompts (UAC) are switched off | 3 |
| Crashes in the last 30 days | 5 each, up to 15 |
| 3 or more sudden shutdowns in 30 days | 5 |
| Age | 1 for each year beyond 3, up to 10 |

Grades: 85 and above Excellent, 70 to 84 Good, 50 to 69 Fair, below 50 Poor.

The four manual checks do not change the score. A failed screen check turns the Screen part to Weak.

## Age

In order of preference: the build date in `notes.json` (`built`), then the model's release year (`madeYear`), then the processor's release year plus one.
