# Optional: build date from the maker

Only with the person's yes. This sends the laptop's serial number to the maker's website.

## Lenovo

Lenovo's support site answers a serial number with the factory build date, the ship date, the country it was shipped to and the original configuration. Tested once, on 15 Dec 2026, on one ThinkPad. It is the endpoint Lenovo's own support page uses and is not a documented API, so it may stop working.

In PowerShell, `curl` is a different command; call `curl.exe`.

```
curl.exe -s -m 25 -A "Mozilla/5.0" "https://pcsupport.lenovo.com/us/en/api/v4/upsell/redport/getIbaseInfo" -H "content-type: application/json" --data "{\"serialNumber\":\"SERIAL\",\"country\":\"us\",\"language\":\"en\"}"
```

In the reply, under `data.machineInfo`:

- `buildDate` goes to `built` in `notes.json`, with `builtBasis`: "Build date from Lenovo's records for this serial number."
- `shipDate` and `shipToCountry` can become one `history` entry, for example `{ "date": "2019-03-15", "title": "Shipped to the Netherlands", "text": "Lenovo's records show it left the factory for the Netherlands." }`.
- `baseStartDate` is when the first warranty began; it can be another `history` entry.
- `specification` is an HTML table of the original parts. If its "Hard Drive" row gives a size that differs from the drive in `scan.json`, set `original.disk` to that size.

Use only what the reply states. If the request fails or returns no machine, skip this step.

## Other makers

No lookup is set up. Use `madeYear` from what you know about the model, or leave it out.
