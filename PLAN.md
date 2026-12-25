# First Bell plan

## Phases

Each phase ends with a building app, passing tests and a short report. Work stops there until digi answers.

### Phase 0: test the risks

Small experiments in `spikes/`, results in `spikes/RESULTS.md`.

1. Read the 20 newest inbox messages from Apple Mail, time it, confirm nothing is marked as read
2. Read and write the Shortcuts folder in iCloud Drive, note every prompt
3. Summarize three English and three Turkish mails with Foundation Models
4. Generate, sign and import a tiny Shortcut that saves a file
5. Two builds with the self-signed certificate, check that the Mail permission survives
6. Universal app for macOS 14 with weakly linked Foundation Models
7. Widget without a Team ID

### Phase 1: mail

- Xcode project, `BellCore`, `BellMail`, `BellSummary`, fake providers and demo mode
- Database and migrations
- Apple Mail provider: accounts, newest first, time limits, duplicates by Message-ID
- Importance rules with a pattern data file and fixtures in English and Turkish
- Deadline finder in both languages
- Foundation Models engine and plain engine
- Skipped list, basic popover

Needs from digi: redacted samples of real Google Classroom and school mail.

### Phase 2: briefs and actions

- Scheduler: three briefs, missed brief after sleep, refresh about every 30 minutes
- Notification grouping
- Reminders and Calendar actions
- Main window and history

### Phase 3: health and iPhone

- `BellHealth`: parser, hourly source choice, sleep, daily totals, averages
- The Shortcut, `health.txt`, `brief.txt`, weekly recap
- `shortcut/DEVICE_TEST.md`

Needs from digi: a borrowed iPhone for 15 minutes.

### Phase 4: setup and polish

- Setup window, Help window, "Check my setup", Settings
- Turkish, accessibility, app icon
- Widget, only if Phase 0 approves it

### Phase 5: release

- Signing, DMG, Sparkle feed, a real update test
- Website, `README.md`, `PRIVACY.md`, `RELEASING.md`, `ROADMAP.md`, MIT license
- Test on a clean macOS user account

## Open risks

| Risk | Why it matters | How it gets settled |
|---|---|---|
| Mail scripting is too slow on large inboxes | The first brief must arrive within the 3 minute setup | Phase 0, 1 |
| Reading a body marks mail as read | Breaks a hard rule | Phase 0, 1 |
| Mail permission is lost after each update | Every update would break the app for people | Phase 0, 5 |
| Unsandboxed access to another app's iCloud folder prompts or fails | The health path depends on it | Phase 0, 2 |
| Turkish quality of the on-device model | Half of the audience | Phase 0, 3 |
| Generated Shortcut cannot be signed or imported | Falls back to building it by hand | Phase 0, 4 |
| Widget cannot share data without a Team ID | Moves to version 2 | Phase 0, 7 |
| Only one macOS version and one Apple silicon Mac at hand | macOS 14 and Intel behavior can be built and partly run, but not proven | Rosetta, a macOS 14 virtual machine or a borrowed Mac before release |
| No iPhone at hand | The Shortcut stays unproven until the borrowed iPhone test | End of Phase 3 |
| Classroom mail wording is not documented | Receipt rules need real samples | Start of Phase 1 |
