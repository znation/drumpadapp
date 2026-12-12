# M0 real-hardware capture runbook

This runbook turns one SMC-PAD hardware session into a consistent result the
team can act on: the pad note numbers per preset/bank, the endpoint names over
each transport, and the quirks. It is the capture procedure for M0's exit —
"Pad note port + note ranges identified on real hardware; quirks documented"
(PLAN.md §11), the Bluetooth-only/USB criteria of §12, and the
Settings-pairing quirk of §13.

Everything below is collected from instruments the app already ships. You do
not need to write any code or attach any debugger.

## 1. What to bring back

- **Endpoint names** as the app sees them over **USB-C** and over
  **Bluetooth**. Open the grown-ups sheet (the sheet behind the gear button)
  and read the **Connection** row. It shows either
  `Connected controller: <name>` or `No controller connected`
  (`GrownUpsSheetWording.controllerRow(name:)`). Write down the exact
  `<name>` for each transport.
- **Note numbers**: for every SMC-PAD preset/bank you test, which MIDI note
  number each of the 16 pads sends (fill in the template in §5).
- **Observed quirks**: anything that differs between presets, transports, or
  pads (latency, dead pads, stuck notes, pads the app does not auto-map).

## 2. In-app strike pass (quick look)

1. Open the grown-ups sheet → **Controller activity** section.
2. Strike each of the 16 pads **once**, in reading order (pad 1 first).
3. Read each strike's row: the format is `Note <n> · vel <v> · pad <p>` for
   a routed strike (pad numbers are 1-based, matching the on-screen grid),
   and `Note <n> · vel <v> · unmapped` when the event mapped to no pad
   (`GrownUpsSheetWording.activityRow(_:)`). Before any strike the section
   reads `No MIDI events yet.` (`GrownUpsSheetWording.emptyActivityRow`).
4. Note the main screen's status line while listening: it reads
   `Listening for pads… N/16` (`RootViewWording.statusText`) during
   discovery — N counts distinct notes auto-map has observed.

**Caution:** the on-screen monitor keeps only the newest 32 events
(`MIDIActivityLog.capacity`), so a long session scrolls the earliest strikes
away. Use the system-log pass (§3) for the full capture.

## 3. Full system-log capture (the complete record)

The app mirrors every decoded MIDI event, every endpoint appearance/removal,
and every refused MIDI startup to the system log via `MIDIDiagnostics`
(`Sources/DrumPadApp/MIDIDiagnostics.swift`), with:

- **subsystem** `com.drumpad.DrumPadApp`
- **category** `MIDI`

The app must have been launched at least once on the device for its logs to
be collected (os_log retains recent entries).

### Collect with Console.app

1. Connect the iPad to the Mac and open **Console.app** (Utilities).
2. Select the iPad in the sidebar.
3. In the search field use the predicate:
   `subsystem == "com.drumpad.DrumPadApp" AND category == "MIDI"`
4. Run the strike passes (§2 and §4) and let Console capture; then
   **File → Save…** the captured text and attach it to your results.

### Collect with `log collect` (Mac-side, for Xcode/sysdiagnose-style capture)

```
xcrun devicectl help            # confirm device pairing first
log collect --device-name <iPad-name> --last 10m --output drumpad.logcollect
```

`log collect` writes a binary archive; the report tool reads a UTF-8 text
path. Convert it first, then run the tool on the converted file:

```
log show drumpad.logcollect --predicate 'subsystem == "com.drumpad.DrumPadApp" AND category == "MIDI"' --level debug > drumpad-capture.log
swift Tools/m0_capture_report.swift drumpad-capture.log
```

(If your toolchain lacks `--device-name`, capture on the iPad via Console.app
or a sysdiagnose instead; either way the filter above applies. You can also
start a live stream while striking: `log stream --predicate 'subsystem ==
"com.drumpad.DrumPadApp" AND category == "MIDI"' --level debug` on a Mac
attached to the device via Xcode Devices.)

### What each mirrored line means

| Logged line | Meaning |
| --- | --- |
| `midi event endpoint=<name> note=<n> velocity=<v> pad=<p>` (debug) | One decoded MIDI event: which endpoint it arrived from, its note number and velocity, and the 0-based pad its outcome routed to (`pad=nil` when it mapped to no pad). |
| `endpoint appeared id=<id> name=<name>` (info) | A MIDI endpoint (the SMC-PAD) appeared to CoreMIDI — this is when the app can first see it. |
| `endpoint disappeared id=<id>` (info) | The endpoint went away (unpaired, out of range, cable unplugged). |
| `midi start refused status=<OSStatus>` (error) | MIDI subsystem startup was refused with that `OSStatus` — the cause of an inert link. If you see this, the Connection row will read: `DrumPad could not start its MIDI system, so no controller can connect. DrumPad retries on the next foreground return.` |

Event lines log at `.debug`, so raise the log level in your capture (the
predicate above with `--level debug`, or in Console.app enable
**Action → Include Debug Messages** / include info+debug levels for the
process) — otherwise note lines will be missing.

To turn the finished capture into the §5 result data without hand-reading
log lines, run `swift Tools/m0_capture_report.swift <captured-log-path>` —
the script scans the export for the four mirrored formats (`midi event
endpoint=…`, `endpoint appeared id=… name=…`, `endpoint disappeared id=…`,
`midi start refused status=…`) and prints a markdown report of endpoints,
notes per endpoint (1-based pads, min–max velocity), unmapped notes, and
anomalies. Pinned by `M0CaptureReportTests` (Tests/DrumPadAppTests).

## 4. Bluetooth pass (and the §13 Settings-pairing quirk)

Rules the app itself ships (the in-app **How to connect** help,
`RootViewWording`):

1. `With Bluetooth on, pair your SMC-PAD from inside DrumPad — never pair it
   in iOS Settings.` (`stepBluetoothPairing`)
2. `If a connection fails, forget/unpair the SMC-PAD in iOS Settings first,
   then pair again inside the app.` (`stepSettingsRecovery`)
3. `No Bluetooth? Plug the SMC-PAD in over USB-C — it works with no setup.`
   (`stepUSBFallback`)

So: **never pair in iOS Settings.** If a previous Settings-pairing left the
pad stuck, do step 2 first.

Procedure:

1. Make sure the pad is **not** paired in iOS Settings (unpair there if it
   is), Bluetooth on, DrumPad open.
2. Trigger pairing **from inside the app**: strike pads until the status
   line leaves `Listening for pads… N/16` and discovery completes, or use
   the grown-ups sheet's Connection section (and its Bluetooth blocker row,
   if one appears, names the fix: Bluetooth off for DrumPad or for the iPad).
3. If discovery fails, follow the three steps above verbatim and retry.
4. Once connected, repeat the 16-pad strike pass (§2), recording for each
   strike whether it **sounds** and whether it **flashes its on-screen pad**.
5. Do the same 16-pad strike pass over **USB-C** for comparison (§12's
   criteria 1/2: all 16 pads sound correctly over both Bluetooth-only and
   USB).

## 5. Result template

Copy this into your answer to the director (or onto the QUESTIONS.md M0
entry when one is open). Fill every preset/bank you tested.

### Endpoint names

| Transport | Controller name (as shown in the Connection row) |
| --- | --- |
| USB-C | `Connected controller: ` … |
| Bluetooth | `Connected controller: ` … |

### Note numbers per preset/bank (all 16 pads, 1-based grid labels)

| Preset/bank | Pad 1 | Pad 2 | Pad 3 | Pad 4 | Pad 5 | Pad 6 | Pad 7 | Pad 8 | Pad 9 | Pad 10 | Pad 11 | Pad 12 | Pad 13 | Pad 14 | Pad 15 | Pad 16 |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| (name) | note | note | note | note | note | note | note | note | note | note | note | note | note | note | note | note |

(Read each note number off the Controller activity rows — `Note <n> · vel
<v> · pad <p>` — or off the captured `midi event` log lines; the log's `pad=`
is 0-based, so add 1 to match the grid.)

### Strike results per transport

| Pad | Sounds over BT? | Flashes over BT? | Sounds over USB-C? | Flashes over USB-C? |
| --- | --- | --- | --- | --- |
| 1…16 | yes/no | yes/no | yes/no | yes/no |

### Quirks

- (One line per quirk: which pad/preset/transport, what happened, and
  whether the system log shows anything unusual around it.)

### Attachments

- The captured system-log text (§3) or its `.logcollect` archive.
- Screen recording or photos, if a visual quirk is easier to show.

## Where to return results

Give the filled template (and attachments) to the **director** — or answer
the **M0 entry in QUESTIONS.md** when one is open. The team turns it into
auto-map hardening and the documented quirks list.
