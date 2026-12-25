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
- Event dates, such as a trip or a party, shown in the words of the mail and kept apart from deadlines (added by digi on 25 December 2026)

Needs from digi: redacted samples of real Google Classroom and school mail.

### Phase 2: briefs and actions

- Scheduler: three briefs, missed brief after sleep, refresh about every 30 minutes
- Notification grouping
- Reminders and Calendar actions
- Main window and history

The Health page of the main window and the weekly recap come with Phase 3, because they need health data.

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
| Mail is slow right after it starts | Bodies can time out during the first brief | Phase 1: details first, bodies later, retries |
| Read status on the mail server | Checked only in Mail on the Mac so far | Phase 1: compare with webmail |
| Turkish quality of the on-device model | Half of the audience | Phase 1: larger test set, sentences checked in code |
| Widget without a Team ID | Moves to version 2 if it asks again after a restart or update | Restart test at the end of Phase 0 |
| Sparkle and Open Anyway with a self-signed app | Updates could lose permissions or ask again | Phase 5 |
| Only one macOS version and one Apple silicon Mac at hand | macOS 14 and Intel behavior can be built and partly run, but not proven | Rosetta, a macOS 14 virtual machine or a borrowed Mac before release |
| No iPhone at hand | The Shortcut stays unproven until the borrowed iPhone test | End of Phase 3 |
| Classroom mail wording is not documented | Receipt rules need real samples | Start of Phase 1 |
